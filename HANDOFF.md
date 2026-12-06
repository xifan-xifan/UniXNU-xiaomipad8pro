## 2026-12-06 18:3x 隐形白按钮有了判决：不是玻璃，是需要中间缓冲的那批画法整块丢失（opacity<1 / mask-image / blend isolation 到面板上就是零）

- 新仪器 `tooling/native/ink-ladder-check.ps1`：一页 15 格，每格一种画法，两枚角标（红=视口左上、蓝=右下）让 `ink-ladder.py` 自己在面板图上定位网格，不信页面给的坐标。首跑 `ladder02`：`opacity:.6` 的叶子格 max=0 ink=0、父层 `.6` 格 0、`mask-image` 格 0、blend isolation 格 0；而 `translateZ(0)`+`.6` 与 `will-change`+`.6` 都是 153（=255x.6，正确），`rgba(255,255,255,.6)` 也是 153，`backdrop-filter` 255，svg/text/gradient 全部 255。
- 结论的骨架：丢的是"要先做一层组缓冲再合成"的那些画法，而且是整块丢（0），不是 alpha 被乘两次；像素自己带 alpha 的和走合成器自带 opacity 的都完好。这正好是 B 站那条现象的形状：图标常驻 opacity<1 所以看不见，`:hover` 把它们提到 1 所以鼠标一到就出现。
- 还没做：真正的 B 站页面自己的 bar 要用 `control-on-panel-check.ps1` 量（`-FlipAB` 那条腿今天才第一次能跑）；日历那块的板级证据继续加：没有 WidgetRenderer、没有 `WidgetArchives`、没有 `~/Library/Caches/com.apple.chronod`，60 分钟日志里没有任何一次 renderer 拉起尝试，chronod 自己报 `unable to load FuseBoard` 与连不上 AppleKeyStore；`WidgetRenderer.framework/WidgetRenderer` 是断链（`Versions/A` 只有 Resources/_CodeSignature），`launchctl asuser 501` 那个路径回 `posix_spawn(): 2`。
- 又抓到一根同族的坏仪器：`widget-host-check.ps1` 的 scp 写成 `-o UserKnownHostsFile=($env:TEMP + ...)`，PowerShell 在参数模式下把它拆成 `-o`、`UserKnownHostsFile=`、`D:\Temp\piano-known-hosts` 三个参数，所以拉图必然失败、只能报 no panel shot。已改成预先算好的 `-oUserKnownHostsFile=$KH`，`tests/test-leg-paths.ps1` 现在把这种参数形状一起扫。
- 详见 `docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`。

