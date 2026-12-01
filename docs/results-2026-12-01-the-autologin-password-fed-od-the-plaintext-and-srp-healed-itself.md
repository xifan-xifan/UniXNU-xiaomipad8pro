# 2026-12-01 23:43 CST 自动登录把明文口令喂给了 OD，SRP 自己修好了

## 机主报的现象

"密码是多少，123456 怎么不对了"。查下来：11-29 改过一次的口令，其 OD 记录和 `/etc/kcpassword`
后来被回滚成种子口令（`docs/results-2026-11-29-account-password-and-the-e-drive-sweep.md` 记的那次改动
在重启后被 OD 补回 SRP、记录从 3036 变回 3873 字节，之后某个时刻又整体回到种子值），
所以能用的又只剩种子值。两个口令的具体值都在 `private/`，不入库。

## 正规路今天又各试了一次，都不动影子

| 试的东西 | 结果 |
| --- | --- |
| `sysadminctl -resetPasswordFor piano -newPassword <新> -adminUser piano -adminPassword <旧>` | 先打 `resetting password for piano. (Keychain will not be updated!)`，随后 `SystemConfiguration commitChanges failed`；写前写后的 `SALTED-SHA512-PBKDF2` salt/entropy 逐字节相同，等于没改 |
| `dscl . -passwd /Users/piano <旧> <新>` | `eDSOperationFailed (-14483)`，和 11-29 一致 |
| `security set-keychain-password -o <旧> -n <新> -s <kc>` | `-n`/`-s` 都不是合法选项，只回用法；`set-keychain-password` 的真用法是 `[-o old] [-p new] [keychain]`，`-o`/`-p` 直接给值，不需要 pty |

结论没变：凡是经过 `authorization`/`localauthenticationd` 的改口令路在这台机器上都不可用，
只有校验那条（`dscl . -authonly`）是好的，所以仍然直接写 OD 记录。

## 实际做的（全部实机）

1. 先用种子工具那套 11 字节循环键（`KCPASSWORD_KEY = 7d895223d2bcddeaa3b91f`）解 `/etc/kcpassword`
   拿到旧值，再用它复算记录里的 `SALTED-SHA512-PBKDF2`（salt `738c7194…`、迭代 40000），
   entropy 逐字节相同——先证明我们对格式的理解和 OD 一致，才敢往下写。
2. 新影子：新随机 salt、迭代 10000、entropy = `pbkdf2_hmac(sha512, <新值>, salt, 10000, 128)`；
   `authentication_authority` 的 HASHLIST 收成只剩 `SALTED-SHA512-PBKDF2`，Kerberosv5 那条原样留着
   （它是两条元素的数组，不是单串，只换第一条）。整条记录重建成二进制 plist，`cat >` 落盘保 inode、
   `root:wheel 600`，然后 `killall opendirectoryd`。
3. `/etc/kcpassword` 同步换成新值的异或码（6 字符补到 12 字节块），自动登录才不和账号脱节。

## 验证

| 检查 | 结果 |
| --- | --- |
| `dscl . -authonly piano <新值>` | RC 0（写后立刻一次，重启后再一次） |
| `dscl . -authonly piano <旧值>` | `eDSAuthFailed (-14090)`（写后立刻一次，重启后再一次） |
| 07:47:20 PST 重启后自动登录 | `who` 有 `piano console`，`pgrep -x Finder` 在，`pgrep -x SecurityAgent` 不在 |
| 重启后把记录拉回本地离线复算 | `SALTED-SHA512-PBKDF2` 对新值 True、对旧值 False |

值得记的新行为：OD 在重启后自己把 `SRP-RFC5054-4096-SHA512-PBKDF2` 补回了记录和 HASHLIST，
而且 verifier、salt、迭代全是新的（`6a00764b…` / `fa62f95f…` / 53475）。它拿不到旧影子，只能是拿自动登录
喂进来的明文口令重算的。也就是说自动登录顺带把 SRP 修对了，以后改口令不必手工构造 SRP verifier——
11-29 那次"SRP 留着只会指回旧口令"的担心，在有自动登录的机器上不成立。

## 副作用

`login.keychain-db` 的口令既不是新值也不是种子值（两个都 `unlock-keychain` 失败），重启后文件从
120,864 变成 44,056、mtime 落在本次启动内，即 securityagent 自己把它重建了，桌面上没有弹解锁对话框
（`SecurityAgent` 没起）。这台板子的联网不依赖钥匙串：`networksetup -listallhardwareports` 把 en0 报成
Ethernet（MAC `02:50:49:41:4e:01`），而 `security find-generic-password -l "Xiaomi_36A1"` 在 login 和
`/Library/Keychains/System.keychain` 里都查不到，重启后 en0 仍然自己拿到 192.168.31.98 且默认路由在它上面。
所以钥匙串重建不影响往返切换和真流量检查，只当观察点记着。

回滚材料：`private/piano-auth-backup-20261201/live-before-restore.plist`、`kcpassword-live.bin`、
`live-now.plist`（改前记录与改前 kcpassword），板子上另有 `/tmp/piano.live.073902.plist`、`/tmp/kcp.0739.bin`。
