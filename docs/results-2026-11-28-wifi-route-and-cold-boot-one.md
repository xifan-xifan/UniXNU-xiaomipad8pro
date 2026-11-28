# 2026-11-28 控制面换到 Wi-Fi：平板的 root shell 在 192.168.31.98:2222，第一次冷启动验收（ul15-cold1）通过

## 1. 为什么换路线

USB NCM 的设备到主机方向整条冻住（`PianoDwc3: net: … to the Mac` 从 113 帧起不再涨，`TX stalls 0, restarts 0`
抓不到这种停），所以 `169.254.80.2` 的 root SSH 一直 `Connection timed out`，验收里"写入后重启读回"这一项被卡住。
同一发开机里 Wi-Fi 这条是活的：`PianoWifi` 自己报关联期间收到 12,938 帧 / 3,660,055 字节，发出 1,654 帧（1,619 帧被 ack）。
于是这轮开始，控制面只走 en0，COM 口和 USB 复合设备一概不碰。

- `tooling/native/find-tablet.py`：按 `/24` 扫 `2222` 端口找平板，地址由路由器给，会变，所以每轮重新发现。
- `tooling/native/wifi-round.ps1`：一轮验收的全部动作 —— 读状态、写标记、`shutdown -r +1`、等回来、读回、算判定，
  过程写进 `logs\wifi-rounds\<marker>.md`。`-DryRun` 只写标记不重启。

`sw_vers -productVersion` 在这发上是 **27.3**。

## 2. ul15-cold1（三次冷启动里的第 1 次）：通过

| 时刻 | 读数 |
| --- | --- |
| 22:31:13（重启前） | `kern.boottime` = `1795870495`（20:54:55），load 750.35 721.22 656.32 |
| 22:31:20 | 写入 `/Users/piano/Desktop/ul15-cold1.txt`，`md5 -q` = `5f3d08cb6e0e4e3b6086da83cfe9af44` |
| 22:32:26 | `shutdown -r +1` 到点，SSH 断开 |
| 22:33:24 | 新的 `kern.boottime` = `1795876404` |
| 22:38:24 | 端口 2222 又能拿到 root shell（离关机时刻约 5 分钟），`up 5 mins`，load 525.33 287.66 127.20 |
| 22:38:42 | 重启后再算 `md5 -q /Users/piano/Desktop/ul15-cold1.txt` = `5f3d08cb6e0e4e3b6086da83cfe9af44` |

判据：`kern.boottime` 从 1795870495 变成 1795876404，这是一次真的冷启动；重启前后同一个文件同一个 MD5，
Data 上的写入原样活过了重启。装机集没动（`boot_a` 仍是 `df6d5a18…`，ESP 仍是 `esp-mac-trial.img` `42eae0f9…`）。

顺带记两条：`shutdown -r +1` 从 SSH 里跑会回一行 `shutdown: [pid] can't detach from console` 加
`System shutdown time has arrived`，看着像错，实际照样重启；重启到 root shell 可用只要 5 分钟，
比之前记的"launchd 排到我们的 RunAtLoad 要 400 s"更快，说明这发的 sshd 不是靠那个排程起来的。

## 3. 这轮踩到的两个脚本坑（已修）

1. `printf "%s\n" "$line"` 这种写法经过 PowerShell 拼字符串再交给远端 sh，双引号丢了以后
   `%s\n` 变成 `%sn`，而且带空格的文本被拆成多个参数，printf 对每个参数复用同一格式，
   结果标记文本里的空格全变成字面 `n`。MD5 比较仍然成立（重启前后读的是同一份字节），但标记内容被写坏了。
   现在远端一律用单引号：`printf '%s\n' 'TEXT'`，并用 `od -c` 复核过字节。
2. `$back = SshRemote $ip2 "..." + $Marker + "..."` 这种不加括号的写法，PowerShell 把 `+` 当成了位置参数，
   报 `Cannot convert value "+" to type System.Int32`（因为第三个位置参数是 `-tries`）。已加括号。

## 4. 下一步

三次冷启动还剩两次；两轮 Android 到 macOS 的往返、硬复位恢复、以及 v2 的日用项还没做。
重启后 load 525 这个量级要先解释掉再谈日用：这不是"开机风暴"的尾巴，它从上一发的 750 只是降到了同一个量级。
