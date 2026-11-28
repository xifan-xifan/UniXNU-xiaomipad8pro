# 2026-11-29 凌晨：同一次启动里 load 自己退去了，ps/top/sample 又能跑完

装机集不变：`boot_a` macOS `df6d5a18...` / Android `7c444a2d...`，ESP `42eae0f9...`。
本篇接 `results-2026-11-29-the-storm-persists-and-introspection-is-the-wall.md`，是它两小时之后的复查。

## 一、复查读数

被复查的启动是 `kern.boottime` = Sun Nov 29 00:32:58（改密码之后那次重启），同一个 `boot_a`，
同一块 trial ESP，启动参数没有动过。

| 时刻 | 读数 |
| --- | --- |
| boot+23 min | `load averages: 0.30 11.91 45.38` |
| boot+24 min | `0.37 11.36 44.60`，`ps -Ac` 500 个进程，40 s 内返回 |
| boot+25 min | `0.40 11.55 44.86` |
| boot+27 min | `0.43 5.34 33.44`，`nproc` 500 |

上一篇里 `ps -Ac` / `top -l 1` / `sample 172` 三个都跑不完，这次同一条命令、同一个 shell：

- `ps -Ac`：立刻返回，500 行；
- `top -l 2 -o cpu -s 3`：返回，稳态只有 `top` 自己 10.6%、`kernel_task` 8.4%、`WindowServer` 1.3%，
  `kernel_task` 107 线程；
- `vm_stat`、`sysctl -n vm.loadavg`、`ps | wc -l` 全部秒回。

也就是说"按 pid 深挖过不了"这堵墙在这一次启动里不存在。`load15` 还留着 33 这个数字，说明尖峰确实出现过，
只是在这一次启动里它大约在 boot+20 min 前后自己退掉了，而上一篇那次到 boot+25 min 还在往 675 涨。

## 二、不把它当结论

两次启动的差别没有解释。已排除的和已知的：

- powerlog 策略和上次一样生效，`PerfPowerServices` 不在；
- 两次之间唯一确定变化的是目录服务记录（ShadowHash 重写、`killall opendirectoryd`、`kcpassword` 重写、
  自动登录仍然工作），没有理由认为这能改变内核里的可运行线程数；
- `machdep.piano_boot_guard` 这次是 `170 pings, longest gap 10.0 s`，`health at 180 s: exec of launchd at 2 s`。

所以"阻塞解除"这句话现在不能说。能说的只有：这台机器存在一种 load 会自己回落的状态，
上一篇的结论"风暴不再随时间退去"至少不是每次都成立。要判断它是不是常态，得有一条完整曲线而不是
隔几分钟戳一次的散点——上一次正是靠散点把它当成了不退去。

## 三、换成了采样器，不再手工戳

在 MacBook（`mac-lan`）上装了一个开机采样器，它每分钟从主机侧连平板一次，平板重启也能靠重连续上：

- 脚本 `/Users/zhangqi/piano-sampler/sampler.sh`，键 `dev2` 的副本（`chmod 600`）；
- LaunchAgent `/Users/zhangqi/Library/LaunchAgents/com.piano.load-sampler.plist`，
  标签 `com.piano.load-sampler`，`RunAtLoad` + `KeepAlive`；
- 输出 `/Users/zhangqi/piano-sampler/load.csv`（`utc,boot_age_s,load1,load5,load15,nproc`）
  和 `raw.log`，各保留最后 4000 行；
- 连不上时写 `down`，所以启动窗口里的失联长度也是数据。

以后每一轮启动都自动留下曲线，验收时不用再靠人守着数。

## 四、顺手做的下一次启动

01:04 左右写了标记 `/Users/piano/Desktop/ul18-curve-a.txt` 后 `shutdown -r`，让采样器从头记录一次完整曲线，
包括 SSH 在 boot+ 多少秒才出现。本篇不预测结果，曲线拿到之后再写。
