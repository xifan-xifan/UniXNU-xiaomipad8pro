# 2026-12-03 16:3x 手指在当前装机集上重新判过一次：上下不反、左右不反

判的对象就是装机集本身：ESP `out/persistent/ul87-nocensus.img`（`eeadc5c5…`）、Metal 插件 CDHash `11b97fe9…`、
kc `42c4e907…`；种子 `b2583ea517732505`、Data store `linux_data` 起始 LBA 117735999 全程未动。

机主在屏前，问「光标跟不跟手指、方向朝哪」，回答：光标跟、方向对。两份判决落在
`logs/touch-axis-ul87-finger.json`（上下）与 `logs/touch-axis-ul87-finger-lr.json`（左右），
`method` 是 `owner-hand`，`state` 是 `normal`，`flip` 记 2、`dpu_flip` 记 4。

判定时那块玻璃上的启动参数（读自读回 boot 1796286686 的 ioreg `piano-boot-args-macos`）里是
`piano-touch=2 piano-touch-flip=2 piano-dpu-flip=4 piano-touch-mode=1 piano-touch-raw=2 piano-touch-display=0 piano-touch-khz=19200`，
线上没有 `piano-touch-inject`；同一 boot `piano-touch-stage=7`、`piano-touch-frames=1796`。
机主作答的那次开机是 1796286453，16:31:01 验收链自己发了一次 console 复位换成 1796286686，两次的触摸旋钮逐字节相同。

意义只有一条：FAIL-0c 比的 measured-good 从 ul81（上一套装机集）挪到了这一套上，`esp-write-round.ps1`
以后拦住的是「比这块玻璃上量到的判决更差的旋钮」，`daily-checks.ps1` 的 4b3 腿读的也是这两份 JSON。

未验证：设备内菜单能不能选条目，仍被实体键门挡住，见
`docs/write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md` 第 4 节 R1。