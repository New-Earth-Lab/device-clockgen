#!/usr/bin/env julia
# Simple test script to verify BNC Clock Generator communication
# Usage: julia +1.11 --project=. test_connection.jl [port]
# Example: julia +1.11 --project=. test_connection.jl /dev/ttyACM1

using LibSerialPort

function test_connection(port="/dev/ttyACM1", baudrate=115200)
    println("Testing BNC Clock Generator connection on $port")
    println("=" ^ 50)

    # Open serial port
    println("Opening serial port...")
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
        # Read response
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
        # Query device ID
        println("\n1. Querying device ID (*IDN?)...")
        id = scpi_query("*IDN?")
        println("   Response: $id")

        # Query system state
        println("\n2. Querying system state (:SYSTem:STATe?)...")
        state = scpi_query(":SYSTem:STATe?")
        println("   Running: $(state == "1" ? "Yes" : "No")")

        # Query channel 1 state
        println("\n3. Querying channel 1 state (:PULSe1:STATe?)...")
        ch1_state = scpi_query(":PULSe1:STATe?")
        println("   Channel 1 enabled: $ch1_state")

        # Query channel 1 delay
        println("\n4. Querying channel 1 delay (:PULSe1:DELay?)...")
        ch1_delay = scpi_query(":PULSe1:DELay?")
        println("   Channel 1 delay: $ch1_delay")

        # Query system info
        println("\n5. Querying system info (:SYSTem:INFOrmation?)...")
        info = scpi_query(":SYSTem:INFOrmation?")
        println("   Info: $info")

        println("\n" * "=" ^ 50)
        println("Connection test completed successfully!")
        println("\nNOTE: Do NOT save parameters to default 1 during testing.")

    catch err
        println("Error: $err")
        rethrow()
    finally
        close(sp)
        println("Serial port closed.")
    end
end

# Run test
port = length(ARGS) > 0 ? ARGS[1] : "/dev/ttyACM1"
test_connection(port)
