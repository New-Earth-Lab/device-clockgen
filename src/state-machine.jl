using LibSerialPort

const NUM_CHANNELS = 8  # BNC 575 can have up to 8 channels

# State machine struct holding device state and connection
Base.@kwdef mutable struct ClockGenHsm <: Hsm.AbstractStateMachine
    context::Hsm.StateMachineContext = Hsm.StateMachineContext()

    # Connection settings. The BNC 525/575 does not expose a USB iSerialNumber,
    # so we can't disambiguate by serial like other devices do — match it via
    # the stable by-id symlink (manufacturer + product) instead of the
    # enumeration-order-dependent /dev/ttyACMn path.
    serial_port_name::String = "/dev/serial/by-id/usb-Berkeley_Nucleonics_Corp_BNC-Pulse_Generator-if00"
    baudrate::Int = 115200

    # Serial port handle
    sp::Union{Nothing, SerialPort} = nothing

    # Cached device state
    running::Bool = false
    channel_enabled::Vector{Bool} = fill(false, NUM_CHANNELS)
    channel_delay::Vector{Float64} = fill(0.0, NUM_CHANNELS)
    channel_mode::Vector{String} = fill("NORMAL", NUM_CHANNELS)
    channel_pcounter::Vector{Float64} = fill(1.0, NUM_CHANNELS)
    channel_ocounter::Vector{Float64} = fill(1.0, NUM_CHANNELS)
    channel_width::Vector{Float64} = fill(0.0, NUM_CHANNELS)

    # Device info
    device_id::String = ""
end

# SCPI command helpers
function scpi_write(sm::ClockGenHsm, cmd::String)
    if isnothing(sm.sp)
        error("Serial port not connected")
    end
    # Commands terminated with CR+LF
    write(sm.sp, cmd * "\r\n")
    sleep(0.01)  # Small delay for device processing
end

function scpi_query(sm::ClockGenHsm, cmd::String)::String
    scpi_write(sm, cmd)
    # Read response until we get CR+LF
    response = ""
    timeout_start = time()
    while time() - timeout_start < 2.0  # 2 second timeout
        if bytesavailable(sm.sp) > 0
            chunk = String(read(sm.sp, bytesavailable(sm.sp)))
            response *= chunk
            if endswith(response, "\r\n")
                break
            end
        end
        sleep(0.01)
    end
    return strip(response)
end

function scpi_set(sm::ClockGenHsm, cmd::String)
    scpi_write(sm, cmd)
    # Read and discard "ok" response
    timeout_start = time()
    while time() - timeout_start < 1.0
        if bytesavailable(sm.sp) > 0
            read(sm.sp, bytesavailable(sm.sp))
            break
        end
        sleep(0.01)
    end
end

# High-level device control functions
function get_running_state(sm::ClockGenHsm)::Bool
    response = scpi_query(sm, ":SYSTem:STATe?")
    return response == "1"
end

function set_running_state(sm::ClockGenHsm, running::Bool)
    # Control T0 (master trigger) directly via PULSe0
    scpi_set(sm, ":PULSe0:STATe $(running ? "ON" : "OFF")")
    sm.running = running
end

function get_channel_enabled(sm::ClockGenHsm, channel::Int)::Bool
    response = scpi_query(sm, ":PULSe$channel:STATe?")
    return response == "1" || uppercase(response) == "ON"
end

function set_channel_enabled(sm::ClockGenHsm, channel::Int, enabled::Bool)
    scpi_set(sm, ":PULSe$channel:STATe $(enabled ? "ON" : "OFF")")
    sm.channel_enabled[channel] = enabled
end

function get_channel_delay(sm::ClockGenHsm, channel::Int)::Float64
    response = scpi_query(sm, ":PULSe$channel:DELay?")
    return parse(Float64, response)
end

# Format a time value (seconds) for SCPI as fixed-point decimal, NEVER scientific
# notation. Julia stringifies small floats in exponent form (e.g. 2.5e-5, 1.0e-6),
# which the BNC 525/575 firmware mis-parses and then clamps the parameter to its
# maximum (~999.99999999975 s). That silently breaks any sub-~100us delay/width.
# 12 decimals (1 ps) comfortably covers the device's 250 ps resolution; the value
# is well within the +-999.99999999975 s range.
fmt_scpi_seconds(x::Real) = @sprintf("%.12f", float(x))

function set_channel_delay(sm::ClockGenHsm, channel::Int, delay::Float64)
    scpi_set(sm, ":PULSe$channel:DELay $(fmt_scpi_seconds(delay))")
    sm.channel_delay[channel] = delay
end

function get_channel_mode(sm::ClockGenHsm, channel::Int)::String
    response = scpi_query(sm, ":PULSe$channel:MODe?")
    return uppercase(strip(response))
end

function set_channel_mode(sm::ClockGenHsm, channel::Int, mode::String)
    # Map GUI mode names to SCPI mode commands
    # Output channels use SINGle/BURSt/DCYCle (not NORMAL)
    scpi_mode = uppercase(mode)
    if scpi_mode == "NORMAL" || scpi_mode == "SINGLE"
        scpi_mode = "SING"
    elseif scpi_mode == "BURST"
        scpi_mode = "BURS"
    elseif scpi_mode == "DCYCLE"
        scpi_mode = "DCYC"
    end
    scpi_set(sm, ":PULSe$channel:MODe $scpi_mode")
    sm.channel_mode[channel] = uppercase(mode)
end

function get_channel_pcounter(sm::ClockGenHsm, channel::Int)::Float64
    response = scpi_query(sm, ":PULSe$channel:PCOunter?")
    return parse(Float64, response)
end

function set_channel_pcounter(sm::ClockGenHsm, channel::Int, count::Float64)
    scpi_set(sm, ":PULSe$channel:PCOunter $(Int(count))")
    sm.channel_pcounter[channel] = count
end

function get_channel_ocounter(sm::ClockGenHsm, channel::Int)::Float64
    response = scpi_query(sm, ":PULSe$channel:OCOunter?")
    return parse(Float64, response)
end

function set_channel_ocounter(sm::ClockGenHsm, channel::Int, count::Float64)
    scpi_set(sm, ":PULSe$channel:OCOunter $(Int(count))")
    sm.channel_ocounter[channel] = count
end

function get_channel_width(sm::ClockGenHsm, channel::Int)::Float64
    response = scpi_query(sm, ":PULSe$channel:WIDTh?")
    return parse(Float64, response)
end

function set_channel_width(sm::ClockGenHsm, channel::Int, width::Float64)
    scpi_set(sm, ":PULSe$channel:WIDTh $(fmt_scpi_seconds(width))")
    sm.channel_width[channel] = width
end

function refresh_device_state(sm::ClockGenHsm)
    try
        sm.running = get_running_state(sm)
        for ch in 1:NUM_CHANNELS
            try
                sm.channel_enabled[ch] = get_channel_enabled(sm, ch)
                sm.channel_delay[ch] = get_channel_delay(sm, ch)
                sm.channel_mode[ch] = get_channel_mode(sm, ch)
                sm.channel_pcounter[ch] = get_channel_pcounter(sm, ch)
                sm.channel_ocounter[ch] = get_channel_ocounter(sm, ch)
                sm.channel_width[ch] = get_channel_width(sm, ch)
            catch
                # Channel may not exist on this model
                break
            end
        end
    catch err
        @warn "Failed to refresh device state" exception=(err, catch_backtrace())
    end
end

# State variables exported via Aeron
function RTCBlock.statevariables(sm::ClockGenHsm)
    state = (;
        serial_port = sm.serial_port_name,
        sm.baudrate,
        sm.running,
        sm.device_id,
    )

    # Add per-channel state
    for ch in 1:NUM_CHANNELS
        state = (;
            state...,
            Symbol("ch$(ch)_enabled") => sm.channel_enabled[ch],
            Symbol("ch$(ch)_delay") => sm.channel_delay[ch],
            Symbol("ch$(ch)_mode") => sm.channel_mode[ch],
            Symbol("ch$(ch)_pcounter") => sm.channel_pcounter[ch],
            Symbol("ch$(ch)_ocounter") => sm.channel_ocounter[ch],
            Symbol("ch$(ch)_width") => sm.channel_width[ch],
        )
    end

    return state
end

const sm = ClockGenHsm()

include("generic-device-state-machine.jl")

# Property setters
Hsm.on_event!(sm, :Top, :serial_port) do payload
    event_info = EventMessage(payload, initialize=false)
    sm.serial_port_name = getargument(String, event_info)
    return Hsm.Handled
end

Hsm.on_event!(sm, :Top, :baudrate) do payload
    event_info = EventMessage(payload, initialize=false)
    sm.baudrate = Int(getargument(Float64, event_info))
    return Hsm.Handled
end

# Connection handling
Hsm.on_event!(sm, :Waiting, :Connect) do payload
    try
        @info "Connecting to BNC Clock Generator on $(sm.serial_port_name)"
        sm.sp = LibSerialPort.open(sm.serial_port_name, sm.baudrate)

        # Query device ID to verify connection
        sm.device_id = scpi_query(sm, "*IDN?")
        @info "Connected to: $(sm.device_id)"

        # Refresh current state from device
        refresh_device_state(sm)

        Hsm.transition!(sm, :Connected)
    catch err
        @error "Failed to connect to BNC Clock Generator" exception=(err, catch_backtrace())
        if !isnothing(sm.sp)
            close(sm.sp)
            sm.sp = nothing
        end
        Hsm.transition!(sm, :Error)
    end
    return Hsm.Handled
end

Hsm.on_exit!(sm, :Connected) do
    if !isnothing(sm.sp)
        close(sm.sp)
        sm.sp = nothing
    end
    sm.device_id = ""
end

# Status polling
Hsm.on_event!(sm, :Connected, :StatusRequest) do payload
    try
        sm.running = get_running_state(sm)
    catch err
        @warn "Status poll failed" exception=(err, catch_backtrace())
    end
    return Hsm.Handled
end

# Global Run/Stop
Hsm.on_event!(sm, :Connected, :Run) do payload
    try
        set_running_state(sm, true)
        @info "Clock generator started"
    catch err
        @error "Failed to start clock generator" exception=(err, catch_backtrace())
    end
    return Hsm.Handled
end

Hsm.on_event!(sm, :Connected, :Stop) do payload
    try
        set_running_state(sm, false)
        @info "Clock generator stopped"
    catch err
        @error "Failed to stop clock generator" exception=(err, catch_backtrace())
    end
    return Hsm.Handled
end

# Channel Enable/Disable (channels 1-8)
for ch in 1:NUM_CHANNELS
    let ch = ch  # Capture loop variable
        # Enable channel
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)Enable")) do payload
            try
                set_channel_enabled(sm, ch, true)
                @info "Channel $ch enabled"
            catch err
                @error "Failed to enable channel $ch" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end

        # Disable channel
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)Disable")) do payload
            try
                set_channel_enabled(sm, ch, false)
                @info "Channel $ch disabled"
            catch err
                @error "Failed to disable channel $ch" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end

        # Set channel delay
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)Delay")) do payload
            try
                event_info = EventMessage(payload, initialize=false)
                delay = getargument(Float64, event_info)
                set_channel_delay(sm, ch, delay)
                @info "Channel $ch delay set to $(delay)s"
            catch err
                @error "Failed to set channel $ch delay" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end

        # Set channel mode (NORMAL, SINGLE, BURST, DCYCLE)
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)Mode")) do payload
            try
                event_info = EventMessage(payload, initialize=false)
                mode = getargument(String, event_info)
                set_channel_mode(sm, ch, mode)
                @info "Channel $ch mode set to $mode"
            catch err
                @error "Failed to set channel $ch mode" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end

        # Set channel pulse counter (ON cycle count for DCYCLE mode)
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)PCOunter")) do payload
            try
                event_info = EventMessage(payload, initialize=false)
                count = getargument(Float64, event_info)
                set_channel_pcounter(sm, ch, count)
                @info "Channel $ch pulse counter set to $(Int(count))"
            catch err
                @error "Failed to set channel $ch pulse counter" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end

        # Set channel off counter (OFF cycle count for DCYCLE mode)
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)OCOunter")) do payload
            try
                event_info = EventMessage(payload, initialize=false)
                count = getargument(Float64, event_info)
                set_channel_ocounter(sm, ch, count)
                @info "Channel $ch off counter set to $(Int(count))"
            catch err
                @error "Failed to set channel $ch off counter" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end

        # Set channel pulse width
        Hsm.on_event!(sm, :Connected, Symbol("Ch$(ch)Width")) do payload
            try
                event_info = EventMessage(payload, initialize=false)
                width = getargument(Float64, event_info)
                set_channel_width(sm, ch, width)
                @info "Channel $ch width set to $(width)s"
            catch err
                @error "Failed to set channel $ch width" exception=(err, catch_backtrace())
            end
            return Hsm.Handled
        end
    end
end

# Generic channel control via numeric argument
Hsm.on_event!(sm, :Connected, :ChannelEnable) do payload
    try
        event_info = EventMessage(payload, initialize=false)
        ch = Int(getargument(Float64, event_info))
        if 1 <= ch <= NUM_CHANNELS
            set_channel_enabled(sm, ch, true)
            @info "Channel $ch enabled"
        else
            @warn "Invalid channel number: $ch"
        end
    catch err
        @error "Failed to enable channel" exception=(err, catch_backtrace())
    end
    return Hsm.Handled
end

Hsm.on_event!(sm, :Connected, :ChannelDisable) do payload
    try
        event_info = EventMessage(payload, initialize=false)
        ch = Int(getargument(Float64, event_info))
        if 1 <= ch <= NUM_CHANNELS
            set_channel_enabled(sm, ch, false)
            @info "Channel $ch disabled"
        else
            @warn "Invalid channel number: $ch"
        end
    catch err
        @error "Failed to disable channel" exception=(err, catch_backtrace())
    end
    return Hsm.Handled
end

# Refresh all state from device
Hsm.on_event!(sm, :Connected, :Refresh) do payload
    try
        refresh_device_state(sm)
        @info "Device state refreshed"
    catch err
        @error "Failed to refresh state" exception=(err, catch_backtrace())
    end
    return Hsm.Handled
end
