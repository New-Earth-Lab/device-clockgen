#!/usr/bin/env julia
# Full test of BNC Clock Generator driver functionality
# Tests: query, run/stop, channel enable/disable, delay set/get
# NOTE: Does NOT save to defaults

using LibSerialPort

function test_full(port="/dev/ttyACM0", baudrate=115200)
    println("Full BNC Clock Generator Test")
    println("Port: $port")
    println("=" ^ 60)

    sp = LibSerialPort.open(port, baudrate)

    function scpi_query(cmd)
        write(sp, cmd * "\r\n")
        sleep(0.05)
        response = ""
        timeout_start = time()
        while time() - timeout_start < 2.0
            if bytesavailable(sp) > 0
                chunk = String(read(sp, bytesavailable(sp)))
                response *= chunk
                if endswith(response, "\r\n")
                    break
                end
            end
            sleep(0.01)
        end
        return strip(response)
    end

    function scpi_set(cmd)
        write(sp, cmd * "\r\n")
        sleep(0.05)
        timeout_start = time()
        while time() - timeout_start < 1.0
            if bytesavailable(sp) > 0
                resp = String(read(sp, bytesavailable(sp)))
                return strip(resp)
            end
            sleep(0.01)
        end
        return ""
    end

    try
        # 1. Device ID
        println("\n[1] Device Identification")
        id = scpi_query("*IDN?")
        println("    ID: $id")

        # 2. Current state
        println("\n[2] Current State")
        running = scpi_query(":SYSTem:STATe?")
        println("    Running: $(running == "1" ? "YES" : "NO")")

        # 3. Query all channels
        println("\n[3] Channel States")
        for ch in 1:4
            state = scpi_query(":PULSe$ch:STATe?")
            delay = scpi_query(":PULSe$ch:DELay?")
            width = scpi_query(":PULSe$ch:WIDTh?")
            println("    Ch$ch: enabled=$state, delay=$(delay)s, width=$(width)s")
        end

        # 4. Test STOP
        println("\n[4] Testing STOP command")
        println("    Sending :PULSe0:STATe OFF...")
        resp = scpi_set(":PULSe0:STATe OFF")
        println("    Response: $resp")
        sleep(0.1)
        state_after = scpi_query(":SYSTem:STATe?")
        println("    System state after STOP: $(state_after == "1" ? "RUNNING" : "STOPPED")")

        # 5. Test RUN
        println("\n[5] Testing RUN command")
        println("    Sending :PULSe0:STATe ON...")
        resp = scpi_set(":PULSe0:STATe ON")
        println("    Response: $resp")
        sleep(0.1)
        state_after = scpi_query(":SYSTem:STATe?")
        println("    System state after RUN: $(state_after == "1" ? "RUNNING" : "STOPPED")")

        # 6. Test channel disable/enable
        println("\n[6] Testing Channel 1 Enable/Disable")
        orig_state = scpi_query(":PULSe1:STATe?")
        println("    Original state: $orig_state")

        println("    Disabling Ch1...")
        scpi_set(":PULSe1:STATe OFF")
        sleep(0.1)
        new_state = scpi_query(":PULSe1:STATe?")
        println("    State after disable: $new_state")

        println("    Re-enabling Ch1...")
        scpi_set(":PULSe1:STATe ON")
        sleep(0.1)
        new_state = scpi_query(":PULSe1:STATe?")
        println("    State after enable: $new_state")

        # 7. Test delay setting
        println("\n[7] Testing Channel 1 Delay Setting")
        orig_delay = scpi_query(":PULSe1:DELay?")
        println("    Original delay: $(orig_delay)s")

        test_delay = 0.000002  # 2 microseconds
        println("    Setting delay to $(test_delay)s...")
        scpi_set(":PULSe1:DELay $test_delay")
        sleep(0.1)
        new_delay = scpi_query(":PULSe1:DELay?")
        println("    Delay after set: $(new_delay)s")

        println("    Restoring original delay...")
        scpi_set(":PULSe1:DELay $orig_delay")
        sleep(0.1)
        restored = scpi_query(":PULSe1:DELay?")
        println("    Restored delay: $(restored)s")

        println("\n" * "=" ^ 60)
        println("ALL TESTS COMPLETED SUCCESSFULLY!")
        println("\nNOTE: Settings were NOT saved to device memory.")
        println("      Use *SAV <n> to save (n=2-12, avoid n=1 for user default)")

    catch err
        println("\nERROR: $err")
        rethrow()
    finally
        close(sp)
        println("\nSerial port closed.")
    end
end

port = length(ARGS) > 0 ? ARGS[1] : "/dev/ttyACM0"
test_full(port)
