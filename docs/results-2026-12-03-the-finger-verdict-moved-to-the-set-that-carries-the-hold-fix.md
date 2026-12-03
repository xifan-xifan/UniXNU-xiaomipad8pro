# 2026-12-03 20:3x 手指判决挪到带 hold 修复的这一套装机集上

判的对象：ESP `out/persistent/ul92-holdus.img`（`a78459b9307f465d…`）、Metal 插件 CDHash `b08007ff…`
（frontend 0018 把 `ws_main_thread` 认作 display 线程）；种子 `b2583ea517732505`、Data store
`linux_data` 起始 LBA 117735999 全程未动。20:19:29 由 `esp-write-round -Tag ul92holdus` 收尾，
marker `13658b8b5539b3374127f9106ef37152` 写读一致，面板 `mode: live 120 Hz`。

机主在屏前作答：光标跟、方向对。两份判决 `logs/touch-axis-ul92-{ud,lr}.json`（并同步两份
`touch-axis-{ud,lr}-live.json`），`method=owner-hand`、`state=normal`，取值直接读自这次开机：
`piano-touch-flip=2`、`piano-dpu-flip=4`、`piano-touch-stage=7`，线上没有 `piano-touch-inject`，
`kern.boottime` 是 1796300397。

意义：FAIL-0c 的 measured-good 与 `daily-checks.ps1` 4c 的两条轴向腿现在比的是这一套玻璃上量到的旋钮，
ul89 那份判决不再是唯一依据；`ul91`/`ul92` 换的只是 trust cache 与插件，触摸旋钮逐字节未变，所以这一条
不构成回归，只补齐「装机集换了就要重取判决」的规矩。