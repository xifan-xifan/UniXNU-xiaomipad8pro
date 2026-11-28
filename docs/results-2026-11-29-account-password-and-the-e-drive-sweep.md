# 2026-11-29 凌晨：账号口令只能在目录记录上改；顺手把 E: 上散落的 piano 目录收进来

装机集不变（`boot_a` macOS `df6d5a18...`、Android `7c444a2d...`、ESP `esp-mac-trial` `42eae0f9...`）。
口令的具体值属于本机数据，按仓库规矩不进库（`private/*`），这篇只记做法和证据。

## 一、这台机器上"改密码"的正规路是断的，而且断得比上次记录的更彻底

`docs/results-2026-11-27-touch-serves-frames-and-no-password-change.md` 已经记下 `dscl . -passwd` 报
`eDSOperationFailed (-14483)`，原因是镜像里没有 `localauthenticationd`。这次确认它不是权限问题，而是这条路整体不存在：

| 试的东西 | 结果 |
| --- | --- |
| `dscl . -passwd /Users/piano <新值>` | `eDSOperationFailed (-14483)` |
| `sysadminctl -adminUser ... -adminPassword ... -passwd ...` | 只会回显用法，走不到校验 |
| 先建一个全新记录再给它设口令 | `dscl . -passwd /Users/pwprobe ...` 同样是 `-14483`，所以和"旧口令对不对"无关 |

也就是说凡是经过 `authorization`/`localauthenticationd` 的改口令路都用不了；**校验**这条路是好的
（`dscl . -authonly` 正常接受/拒绝）。要让它变正规，得把 `localauthenticationd` 连同它依赖的私有框架补进根镜像，
那是 userland 层的活，不是这次要解的。

## 二、这次是直接在 OD 记录上写影子口令，写之前先证明"我们的算法就是它的算法"

`localauthenticationd` 缺席不影响 OD 记录本身，所以走这条：

1. 先把自动登录用的 `/private/etc/kcpassword` 解出来拿到旧值。它不是经典 autofit 的 AES 那套：
   种子工具 `make-macos-data-seed.py` 自己编的码是 **11 字节循环键异或 + 补到 12 字节块**
   （`KCPASSWORD_KEY = 7d895223d2bcddeaa3b91f`），本机那份 24 字节，解出来是 19 字符。
2. 备份 `/var/db/dslocal/nodes/Default/users/piano.plist`（`65f067ef...`），读出里面的 `ShadowHashData`：
   它内层是个二进制 plist，同时带 `SALTED-SHA512-PBKDF2`（entropy 128、salt 32、迭代 10000）
   和 `SRP-RFC5054-4096-SHA512-PBKDF2`（verifier 512）。种子工具当初写的是迭代 50000、没有 SRP，
   说明这条记录后来被 OD 自己改写过一次。
3. **用旧值复算一遍**：`pbkdf2_hmac(sha512, 旧值, salt, 10000, 128)` 和记录里的 entropy **逐字节相同**。
   这一步做通才敢往下写，等于先证明我们对格式的理解和 OD 一致。
4. 用同样结构生成新影子（新随机 salt、迭代沿用记录里的 10000），把 `authentication_authority` 的 HASHLIST
   收成只剩 `SALTED-SHA512-PBKDF2`（SRP 的 verifier 没法从影子反推，留着只会指回旧口令），整份记录本地重建成
   二进制 plist，落到机器上 `cat > piano.plist`（保 inode、`root:wheel 600`），然后 `killall opendirectoryd`。
5. 同步改 `kcpassword`（异或码，新值 12 字节），自动登录才不会和账号脱节——上次"没敢动口令"就是因为这两处必须一起动。

验证（全部实机）：

| 检查 | 结果 |
| --- | --- |
| `dscl . -authonly piano <新值>` | RC 0 |
| `dscl . -authonly piano deliberately-wrong` / 空值 | `eDSAuthFailed (-14090)`，RC 10 |
| 改完重启一次（00:31:52 下发，`kern.boottime` 00:32:58） | 六个历史标记 MD5 全不变，新标记 `ul17-pw1.txt` `63a7768b...` |
| 自动登录 | `who` 有 `piano console`（那条的时间显示 Nov 25 13:53 是 RTC 步进之前的时钟，不是没重登） |
| `sshd` | `system/com.unixnu.piano-sshd` 在 system 域，登录前就在跑，所以就算自动登录出问题也还有 root 通道 |

OD 在重启后又把 SRP 那条补回了 `authentication_authority`（记录从 3036 变回 3873 字节），但校验用的是影子，
新值过、错值拒，行为是对的。回滚材料齐：`piano.plist` 原件、旧 `kcpassword`、旧口令都收在仓库外（`private/`，不入库）。

**已知副作用**：登录钥匙串 `login.keychain-db` 的口令还是旧值，而自动登录现在喂的是新值，
桌面可能会弹"钥匙串无法登录"。真弹了就把 `~/Library/Keychains/login.keychain-db` 挪开让系统重建（这份是开发镜像自己造的，没有需要保的东西），别删。

## 三、E: 上散落的 piano 目录

盘里那些 `E:\codex\<日期>\<会话名>` 大部分是 Codex 每个会话的工作区空壳（`work/`、`outputs/` 里 0 个文件），
真正有东西的三处都收进仓库的 `retained\` 了：

| 原来在哪 | 现在 | 为什么留 |
| --- | --- | --- |
| `E:\codex\2026-11-17\piano-8-pro-macos-27-3` | `retained\original-plan-and-research-20261117` | 最初的 v2 计划本体（`native-macos-plan-hyperos-3.0.309.md`、`native-plan-revision-2026-11-19.md`、改前的旧版计划）加 11-18/11-19 的上游快照（含当时的 `unixnu.lock`、`feeds.toml`），35 个文件 |
| `E:\codex\2026-11-26\https-github-com-lenzhang-...` | `retained\upstream-snapshots-20261126` | 上游 README/SKILL 中文版和一份《刷机前置检查与执行清单》 |
| `E:\Temp\k27-native-candidate-20261119-a` | `retained\k27-native-candidate-20261119-a` | `xnu-ac9718fb...` 源码快照 + patches，13132 个文件 113.9 MB，本机唯一一份 |
| `E:\project\mesa-src\mesa-cecc0e9.tar.gz` | `retained\mesa-cecc0e9.tar.gz` | 钉住的 mesa 源码包 105.9 MB；`mac-lan` 上没有这份同名的，别当重复 |

删掉的是 11 个空壳目录和一个只有 `git init` 骨架的 `E:\codex\MacOS`（一次提交都没有）。删除前逐目录数过文件数、
也校验过解析后的绝对路径都在 `E:\codex\`、`E:\Temp\`、`E:\project\mesa-src` 之内才动手，脚本先跑 dry-run 再 `--apply`。
