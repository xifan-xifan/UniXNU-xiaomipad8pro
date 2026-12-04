# 2026-12-05 03:4x 这条结论已被推翻，请看 docs/results-2026-12-05-ul113-did-read-its-restart-budget-and-still-parked-without-an-arm-line-what-the-console-actually-says.md

本文当时的判断是 piano-restart-failover=120 落在 ADT 尾巴里、在 kern.bootargs 的 1023 字节裁切之外，所以内核读到 0。
这个判断错了：k27 0066 把尾巴追加进 boot-args，PE_parse_boot_argn 看得到全部（上限 MERGED_MAX = 4095），
1023 只限制走 sysctl 的遗留读者；而 logs/usb-console/ul113-first-com.log 里有开机回显
piano-restart-failover: a restart that is still here 120 s later resets on its own (0: off)，秒数确实读到了。
据此做的 boot_args.py 分类改动与 ul115-failover.img 都已作废（后者与 ul113 功能等价，不装机）。
本文其余关于 02:15 那次 park 的串口原文仍然有效，新记录里引用了它。