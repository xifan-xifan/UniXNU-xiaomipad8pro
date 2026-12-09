/* SPDX-License-Identifier: MIT */
#include "NativeAdrenoDisplayLease.h"
#include "../../../PianoDpu/PianoDpuFlipClient.h"
#include <cassert>
#include <cstdio>

int main()
{
    constexpr uint64_t owner=(1ull<<63)|(1ull<<32);
    const pianodisplay::Fence target{2,owner,0,5,4}, drained{2,owner,0,5,5};
    int surface, memory;
    PianoDpuDirectRequest r{};
    r.flip.size=sizeof(r);
    r.flip.version=kPianoDpuDirectVersion;
    r.flip.surface=&surface;
    r.flip.memory=&memory;
    r.seed=7;
    r.producer=target;
    assert(pianoDpuValidLeaseRequest(r));
    auto bad=r;
    bad.flip.version=1;
    assert(!pianoDpuValidLeaseRequest(bad));
    bad=r;bad.flip.size=sizeof(r.flip);
    assert(!pianoDpuValidLeaseRequest(bad));
    bad=r;bad.flip.surface=nullptr;
    assert(!pianoDpuValidLeaseRequest(bad));
    bad=r;bad.flip.memory=nullptr;
    assert(!pianoDpuValidLeaseRequest(bad));
    bad=r;bad.seed=0;
    assert(pianoDpuValidLeaseRequest(bad));   // a GPU-written base has no unlock seed: the fence carries the revision
    bad=r;bad.seed=0;bad.producer={};
    assert(!pianoDpuValidLeaseRequest(bad));  // with neither seed nor fence there is nothing to certify
    bad=r;bad.producer={};
    assert(!pianoDpuValidLeaseRequest(bad));
    bad=r;bad.lease=&memory;
    assert(!pianoDpuValidLeaseRequest(bad));

    /* The offer's own terms (machdep.piano_adreno_display_lease_terms' req-* rows): six rounds of lease= refusals were a request the
     * display never accepted, and no counter said so. */
    assert(pianoDpuLeaseRequestTerm(r) == PianoDpuLeaseRequestTerm::ok);
    assert(pianoDpuValidLeaseRequest(r));
    {
        auto q = r; q.flip.version = 1;
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::badVersion);
        q = r; q.flip.size = sizeof(r.flip);
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::badSize);
        q = r; q.flip.surface = nullptr;
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::noSurface);
        q = r; q.flip.memory = nullptr;
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::noMemory);
        // A base written only by the GPU has no unlock seed. It is a valid offer (the fence is the revision) and is counted, so
        // the row still shows how often the lease is running on the fence alone.
        q = r; q.seed = 0;
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::ok && pianoDpuValidLeaseRequest(q));
        q = r; q.producer = {};
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::producerNotFresh);
        q = r; q.lease = &memory;
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::heldLease);
        // A base with no slot marked active is a valid offer and no handoff: counted, not refused, so the row is the answer.
        q = r; q.activeSlots = 0;
        assert(pianoDpuLeaseRequestTerm(q) == PianoDpuLeaseRequestTerm::ok && pianoDpuValidLeaseRequest(q));
        for (unsigned i = 0; i < unsigned(PianoDpuLeaseRequestTerm::count); ++i)
            assert(*pianoDpuLeaseRequestTermName(PianoDpuLeaseRequestTerm(i)));
    }

    using adrenodisplay::canAcquire;
    using adrenodisplay::Proof;
    assert(canAcquire(drained,target));
    assert(canAcquire(drained,target,Proof::drain));
    assert(!canAcquire(target,target));
    const pianodisplay::Fence writer{2,owner,0,6,5};
    assert(writer.covers(target) && !canAcquire(writer,target));
    /* The desktop's own shape: the frame being scanned out retired and the next one is already issued. drain refuses it forever, and
     * owner accepts it on the strength of the terms the VM and the swap carry (beginDisplayLease and the outstanding swap). */
    assert(canAcquire(writer,target,Proof::owner));
    assert(!canAcquire(target,target,Proof::owner));      // this very frame has not retired
    assert(!canAcquire({2,owner,0,6,4},target,Proof::owner));   // an older completion, whatever the issue counter says
    assert(!canAcquire({3,owner,0,6,5},target,Proof::owner));   // a reset since the frame
    assert(!canAcquire({2,owner+(1ull<<32),0,6,5},target,Proof::owner));   // the producer's epoch closed and reopened
    assert(!canAcquire({2,owner,0,5,6},target,Proof::owner));   // the completion ahead of the issue counter: not fresh
    /* The pair the desktop hands over: the sample has this frame retired and the next one issued, so a drain can never be
     * certified, while the frame the DPU is about to fetch is. */
    const pianodisplay::Fence retired{2,owner,0,5,5};
    assert(!canAcquire(writer,retired));                // drain: completion 5 against issued 6
    assert(canAcquire(writer,retired,Proof::owner));    // owner: what is on the panel is finished
    assert(canAcquire({2,owner,0,6,6},target,Proof::owner));
    assert(!canAcquire({3,owner,0,6,6},target));
    assert(!canAcquire({4,owner,5,6,6},target));
    assert(!canAcquire({2,owner+(1ull<<32),5,6,6},target));

    /* The term is what the board reports (machdep.piano_adreno_display_lease_terms), so it has to agree with the verdict term for
     * term and attribute the desktop pair to the ring rather than to a term the owner proof shares. */
    using adrenodisplay::acquireTerm;
    using adrenodisplay::Term;
    const pianodisplay::Fence samples[] = {drained, target, writer, retired, {2, owner, 0, 6, 4}, {3, owner, 0, 6, 5},
                                           {2, owner + (1ull << 32), 0, 6, 5}, {2, owner, 0, 5, 6}, {2, owner, 0, 6, 6},
                                           {4, owner, 5, 6, 6}, {0, owner, 0, 6, 6}, {2, 0, 0, 6, 6}};
    const Proof proofs[2] = {Proof::drain, Proof::owner};
    for (const auto &sample : samples) {
        for (unsigned pi = 0; pi < 2; ++pi) {
            const Proof proof = proofs[pi];
            const uint32_t term = acquireTerm(sample, target, proof);
            assert((term == Term::termOk) == canAcquire(sample, target, proof));
            assert(term < Term::termCount && adrenodisplay::kTermNames[term] && *adrenodisplay::kTermNames[term]);
        }
    }
    assert(acquireTerm(target, target, Proof::owner) == Term::termCompletedBehind);   // the frame on the panel has not retired
    assert(acquireTerm({2, owner, 0, 6, 4}, target, Proof::owner) == Term::termCompletedBehind);
    assert(acquireTerm(writer, retired, Proof::drain) == Term::termRingNotDrained);   // the desktop shape, attributed to the ring
    assert(acquireTerm(writer, retired, Proof::owner) == Term::termOk);
    assert(acquireTerm({2, owner + (1ull << 32), 0, 6, 5}, target, Proof::owner) == Term::termProducerMismatch);
    assert(acquireTerm({3, owner, 0, 6, 5}, target, Proof::owner) == Term::termNowNotFresh);   // an odd reset is not a producer, whatever it says
    assert(acquireTerm({4, owner, 0, 6, 5}, target, Proof::owner) == Term::termResetMismatch);
    assert(acquireTerm({0, owner, 0, 5, 5}, target, Proof::owner) == Term::termNowNotFresh);
    assert(acquireTerm(drained, {}, Proof::owner) == Term::termTargetNotFresh);
    assert(acquireTerm({2, owner, 0, 5, 6}, target, Proof::owner) == Term::termOrder);
    for (uint32_t term = 0; term < adrenodisplay::termCount; ++term) assert(*adrenodisplay::kTermNames[term]);

    adrenodisplay::BackingLease mark;
    assert(!mark.held() && !mark.effective());
    assert(mark.begin() && mark.held() && mark.effective() && !mark.begin());
    mark.requestRetire();
    assert(mark.held() && !mark.effective() && !mark.begin());
    mark.end();
    assert(!mark.held() && !mark.effective());
    assert(mark.begin() && mark.effective());
    mark.end();
    std::puts("PASS: display lease request validation, drained-ring proof, producer epochs, refusal terms and release");
}
