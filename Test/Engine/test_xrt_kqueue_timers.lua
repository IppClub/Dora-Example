import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local source_code = [=[
#include "Source/Http/XrtNetwork.c"
#include <assert.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdio.h>

enum { rounds = 2000 };
static xnetport port;
static atomic_int start, done;
static xnetportevent events[3];
static uint32 harvested;

static void *worker(void *unused) {
    for (int i = 1; i <= rounds; ++i) {
        while (atomic_load(&start) != i) sched_yield();
        harvested = xrtNetPortHarvest(&port, events, 1, 0);
        assert(xrtNetPortArmTimer(&port, 3 * i + 1, 0) == XRT_NET_OK);
        atomic_store(&done, i);
    }
    return NULL;
}

int main(void) {
    assert(xrtNetPortInit(&port, xrtNetPortKqueueOps(), NULL, NULL) == XRT_NET_OK);
    // Check both outcomes even if the same thread wins every race below.
    assert(xrtNetPortArmTimer(&port, 1, 0) == XRT_NET_OK);
    assert(xrtNetPortArmTimer(&port, 2, 60000) == XRT_NET_OK);
    assert(xrtNetPortHarvest(&port, events, 3, 0) == 1);
    assert(events[0].iType == XNET_PORT_EVENT_TIMER && events[0].iOpId == 1);
    assert(xrtNetPortCancelTimer(&port, 1) == XRT_NET_ERROR);
    assert(xrtNetPortCancelTimer(&port, 2) == XRT_NET_OK);

    pthread_t thread;
    assert(pthread_create(&thread, NULL, worker, NULL) == 0);
    int cancelled = 0;
    for (int i = 1; i <= rounds; ++i) {
        // Each round owns three IDs. Race cancellation of the first timer
        // against the worker's poll while both threads also add new timers.
        const uint64 first = 3 * i;
        assert(xrtNetPortArmTimer(&port, first, 0) == XRT_NET_OK);
        atomic_store(&start, i);
        if (i & 1) sched_yield();
        int won = xrtNetPortCancelTimer(&port, first) == XRT_NET_OK;
        assert(xrtNetPortArmTimer(&port, first + 2, 0) == XRT_NET_OK);
        while (atomic_load(&done) != i) sched_yield();

        // A successful cancel consumes the ID just like a delivered event.
        unsigned seen = won;
        cancelled += won;
        uint32 count = harvested + xrtNetPortHarvest(&port, events + harvested, 3 - harvested, 0);
        assert(count + won == 3);
        for (uint32 j = 0; j < count; ++j) {
            assert(events[j].iType == XNET_PORT_EVENT_TIMER && events[j].iStatus == XRT_NET_OK);
            uint64 index = events[j].iOpId - first;
            assert(index < 3 && !(seen & (1u << index)));
            seen |= 1u << index;
        }
        assert(seen == 7);
        assert(xrtNetPortCancelTimer(&port, first) == XRT_NET_ERROR);
        assert(!((__xnet_kqueue_ctx *)port.pCtx)->pTimers);
    }
    assert(pthread_join(thread, NULL) == 0);
    xrtNetPortUnit(&port);
    printf("PASS kqueue timer races: %d armed, %d cancelled, %d delivered, none pending\n",
           3 * rounds, cancelled, 3 * rounds - cancelled);
}
]=]

function main()
    if not os.is_host("macosx") then
        print("SKIP: XRT enables its kqueue port on Apple platforms only")
        return
    end
    local engine = assert(os.getenv("DORA_ENGINE_ROOT"))
    xmake_test.temporary(function (directory)
        local source = path.join(directory, "timers.c")
        local executable = path.join(directory, "timers")
        io.writefile(source, source_code)
        os.vrunv(os.getenv("CC") or "clang", {
            "-std=c11", "-pthread", "-O1", "-g", "-fsanitize=thread", "-fno-omit-frame-pointer",
            "-I", engine, "-I", path.join(engine, "Source"), "-I", path.join(engine, "Source/3rdParty"),
            source, "-o", executable
        }, {curdir = directory})
        os.execv(executable, {}, {
            timeout = 30000,
            envs = {TSAN_OPTIONS = "halt_on_error=1:abort_on_error=0:exitcode=66"}
        })
    end)
end
