/* SPDX-License-Identifier: MIT */
#ifndef NATIVE_ADRENO_DISPLAY_LEASE_H
#define NATIVE_ADRENO_DISPLAY_LEASE_H

#include "../../include/PianoDisplayProducer.h"

namespace adrenodisplay {

/* The swap watermark alone can precede another writer, so acquisition asks a
 * proof of the ring with its issue lock held and then publishes the BO
 * exclusion under it. Two proofs are offered for the same backing.
 *
 * drain: nothing at all is in flight, so no job of any connection can still
 * write the backing. It is the strongest statement the ring alone can make,
 * and on a live desktop it is a moment that never comes: WindowServer renders
 * the next frame the instant this one retires, so completion never equals
 * issue at the instant the display worker asks (ul194: hits=0, lease=4075).
 *
 * owner: the frame that is about to be fetched retired, and the exclusion is
 * carried by the VM and the swap instead of by the ring. All three of its
 * terms are checked outside this header: vm_->beginDisplayLease() takes the
 * backing only while one mapping alone reaches every one of its pages
 * (an alias, or a degraded physical index, is a refusal), the VM refuses a
 * new mapping of those pages for as long as the lease is held
 * (NativeAdrenoVm::displayBackingBusy at both map paths), and the display
 * keeps the swap outstanding until the latch, which is the point at which
 * IOMFB hands the surface back to its owner. So the one writer that could
 * still touch the backing is the client that does not own it right now, and
 * a second connection cannot reach it at all. The DPU's own underrun bits and
 * the display context's SMMU faults are the backstop, and the display worker
 * returns to shadow on either. */
enum class Proof : uint32_t { drain, owner };

/* One acquisition asks three things of the same pair of fences, and a refusal has to say which. ul196 measured both proofs at
 * hits=0 on a live desktop with the refusals landing in the lease term, which cannot tell a frame that has not retired from a
 * request whose producer epoch never matched the ring's, so the failing term is what the next round is graded on. */
enum Term : uint32_t {
    termOk=0, termNoFence, termNowNotFresh, termTargetNotFresh, termResetMismatch, termProducerMismatch,
    termIssuedBehind, termCompletedBehind, termOrder, termRingNotDrained, termVm, termBacking, termLate, termAcquired,
    /* What the display was offered. Six rounds of hits=0 with lease= in the thousands were read as the producer's proof refusing,
     * while the A830's terms stayed at zero: the offer never reached the proof. These rows say what the offer was missing. */
    termReqVersion, termReqSize, termReqNoSurface, termReqNoMemory, termReqNoSeed, termReqProducer, termReqHeld, termReqNoSlots,
    /* A held lease can still refuse the frame it is asked about, and today the display's single `dpu-fence` term cannot say which
     * of the five said no. ul224 refused it 11,954 times against 1,452 maps in one boot, which places the refusal at the pre-map
     * check DpuFlip.h:1702, and about 85 % of the frames of a live animation are copies behind exactly that refusal. These rows
     * are the difference between "the frame is not the frame the lease was taken for" and "the fence no longer covers it". */
    termCurIdentity, termCurRetiring, termCurNotCurrent, termCurNoFence, termCurNotCover,
    termCount
};

constexpr const char *const kTermNames[termCount] = {"ok","no-fence","now-not-fresh","target-not-fresh","reset","producer",
    "issued-behind","completed-behind","order","ring-not-drained","vm","backing","late","acquired",
    "req-version","req-size","req-no-surface","req-no-memory","req-no-seed","req-producer-not-fresh","req-lease-held",
    "req-no-active-slot",
    "cur-identity","cur-retiring","cur-not-current","cur-no-fence","cur-not-cover"};

/* The first reason the acquisition cannot proceed, 0 for canAcquire. The order is covers()'s, term for term, and the drain
 * proof's extra term comes last so a sample that drain refuses is attributed to the ring rather than to a term owner shares. */
inline uint32_t acquireTerm(const pianodisplay::Fence &now,const pianodisplay::Fence &target,Proof proof=Proof::drain)
{
    using Fence=pianodisplay::Fence;
    if(!now.fresh())return termNowNotFresh;
    if(!target.fresh())return termTargetNotFresh;
    if(now.reset!=target.reset)return termResetMismatch;
    if(now.producer!=target.producer)return termProducerMismatch;
    if(!(now.issued==target.issued || Fence::later(now.issued,target.issued)))return termIssuedBehind;
    if(!(now.completed==target.issued || Fence::later(now.completed,target.issued)))return termCompletedBehind;
    if(!(now.completed==now.issued || Fence::later(now.issued,now.completed)))return termOrder;
    if(proof==Proof::drain && now.completed!=now.issued)return termRingNotDrained;
    return termOk;
}

inline bool canAcquire(const pianodisplay::Fence &now,const pianodisplay::Fence &target,Proof proof=Proof::drain)
{
    return acquireTerm(now,target,proof)==termOk;
}

class BackingLease {
    bool held_=false;
    bool retiring_=false;
public:
    // Acquisition/release and writers are serialized by the VM lock.
    bool begin()
    {
        if(held_)return false;
        __atomic_store_n(&retiring_,false,__ATOMIC_RELAXED);
        __atomic_store_n(&held_,true,__ATOMIC_RELEASE);
        return true;
    }
    bool held() const {return __atomic_load_n(&held_,__ATOMIC_ACQUIRE);}
    void requestRetire() {__atomic_store_n(&retiring_,true,__ATOMIC_RELEASE);}
    bool effective() const {return held() && !__atomic_load_n(&retiring_,__ATOMIC_ACQUIRE);}
    void end() {__atomic_store_n(&held_,false,__ATOMIC_RELEASE);}
};

}  // namespace adrenodisplay
#endif
