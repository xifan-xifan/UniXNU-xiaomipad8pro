# The open ring filled before login, so the tunnel keeps its own list

`machdep.piano_gpu_opens` answered on the first boot of `ul88-opens` (sha256 `6802132b…`, ESP written at 17:53-18:00 with the store untouched:
`ok the store at LBA 117735999 on linux_data (seed b2583ea517732505, generation 6) IS the one this ESP resumes`, marker `a2b3ed4a…` written before and
read back after, `daily-args: PASS`):

    machdep.piano_gpu_opens: opens 8,WallpaperAerialsExt/4147,VTDecoderXPCService/4147,VTDecoderXPCService/4147,
      VTDecoderXPCService/4149,TextInputSwitcher/4147,TextInputSwitcher/4147,avconferenced/4147,avconferenced/4147
    machdep.piano_gpu_hold: display hold on: 6 tunnel connection(s), 0 outstanding, 0 tickets, 0 ends, fence target 0

Two things come out of it. `4147` is the plugin's own open type and `4149` is the hold tunnel, and a plain media process
(VTDecoderXPCService) reaches `4149` - so opening the tunnel is not restricted to a special client, and "the render server could not open it" is now a
claim about WindowServer specifically, not about the sandbox. Second, the ring was already full of post-login opens, so WindowServer's own open at
pid 158 had been evicted before anything could be read. That is the third branch of the previous document, and it cannot be judged from an eight-entry ring.

So the ring grows to 32, and the tunnel keeps a list of its own: `native_adreno_tunnel_names[16]` filled with `proc_selfname()` at the open that takes
`NativeAdrenoTunnelOpenType`, printed by `native_adreno_tunnel_line()` through `machdep.piano_gpu_tunnels`. A boot opens `4149` a handful of times
(six connections on this one), so this list covers the whole boot, and it is the list the answer has to come from:

- WindowServer or backboardd in `machdep.piano_gpu_tunnels` - the plugin does open the hold tunnel in the render server, and the refusal is inside
  `available()` after the open or in the kernel's answer to method `0x7200+10`.
- absent while `machdep.piano_gpu_hold` still counts its connections - the render server never opens it, and the gate is before the open:
  `gEncodeThread` (patch 0008) or the render-server name test (0014).

Not built, not run.