// SPDX-License-Identifier: BSD-2-Clause-Patent
#pragma once

namespace gopcompose {

// Used under the copy lock. A request can supersede the one in flight. Only the
// work loop publishes a completed wake, so a stale completion cannot light the panel.
struct PanelPower {
    bool wantedOn = true;
    bool pending = false;
    bool ready = true;
    bool wakeComplete = false;

    bool request(bool on)
    {
        if (on == wantedOn)
            return false;
        wantedOn = on;
        pending = true;
        wakeComplete = false;
        return true;
    }

    bool begin(bool &on)
    {
        if (!pending)
            return false;
        on = wantedOn;
        pending = false;
        ready = false;
        return true;
    }

    // Both a panel wake and a backlight-only wake release presentation.
    void finish(bool on)
    {
        ready = on;
        wakeComplete = ready && wantedOn && !pending;
    }

    bool canPresent() const { return wantedOn && !pending && ready; }
};

// The stay-lit hold, spelled by the boot arg piano-backlight=3 that PianoBacklight reads and this driver already parses for the
// callout. On this unit WindowServer asks for display off every 30 s of idle and no pmset, screensaver-domain or caffeinate
// setting stops it; taking the panel down with that request costs the scanout and the frame the user was looking at, and holding
// only the lamps (package/PianoBacklight) leaves a lit lamp over a dark panel. Held means the panel keeps scanning out and stays
// lit while the system is awake; a real system sleep (systemOn false) still goes down the ordinary way.
inline bool stayLitHeld(bool stayLit, bool systemOn, bool apiOn)
{
    return stayLit && systemOn && !apiOn;
}

} // namespace gopcompose
