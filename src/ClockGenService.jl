module ClockGenService
using Hsm
using Aeron
using RTCBlock
using StaticStrings
using SpidersMessageEncoding
using Printf

aeron_ctx::AeronContext = AeronContext()
const event_queue::Channel{Symbol} = Channel{Symbol}(10)
const last_poll = Ref(time())

include("state-machine.jl")

function main(ARGS=[])
    global aeron_ctx = AeronContext()
    RTCBlock.serve(sm, event_queue, aeron=aeron_ctx) do
        # Poll device state periodically
        if time() - last_poll[] > 1.0
            push!(event_queue, :StatusRequest)
            last_poll[] = time()
        else
            sleep(0.01)
        end
        return
    end
end
end
