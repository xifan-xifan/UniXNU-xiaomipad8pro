# 2026-11-29 凌晨：F: 那 184 GB 清干净了，只有 9 张出厂分区图值得留下

上一条（`results-2026-11-29-the-f-drive-sweep-and-what-piano-backup-actually-holds.md`）把 `F:\piano-backup` 里到底装了什么盘清楚了；
这次是按"有用的收进工作目录、没用的删掉"执行。用户口径也再次确认：这台平板在开工前就恢复过出厂设置，
上面没有需要保的数据，也不用再为它留备份。

## 一、真正独家的是 `boot\` 里那 9 张出厂分区图，别的全是可以再长出来的应用数据

184.31 GB 的分布：`media` 52.11、`data-data` 49.21、`data-local-tmp` 37.93、`app` 26.04、`v3` 10.47、`adb` 3.40、
`user_de` 3.30、`verify` 1.19、`system` 0.23、`boot` 0.42。前九项是 11-16 那次从 Android 里 tar 出来的应用与媒体目录，
恢复出厂设置之后就没有对应实体了，删。留的是 `boot\` 那 0.42 GB：

| 文件 | 字节 | SHA-256 |
| --- | --- | --- |
| `boot_a.img` | 100663296 | `019be6f99a1c9a3d3f7d53fec7b7d18f0bff4b7b119422d36b82b7d8f05e53b7` |
| `boot_b.img` | 100663296 | `ec345e825416210bacab262c2275fbfb74cd482a85756003477c0b1865861fa3` |
| `init_boot_a.img` | 8388608 | `e7df8655164e2140457aa0a316a968d3e482c21185e1429a5a752e5a7283b810` |
| `init_boot_b.img` | 8388608 | `15b8ea5d0da88237a49aa59136cea2dd32eed21db8b522102ba03b338f8d6a7c` |
| `vendor_boot_b.img` | 100663296 | `26d3269ba4628767351904b8942c1137d049770121909dd8e6543a623d1305a4` |
| `dtbo_b.img` | 25165824 | `a3c3af684cdf2a0f9ef27b7cc6ac5701509d3ba3183e2e63ef970896f19915ae` |
| `recovery_b.img` | 104857600 | `6a6dfe195bc1bf4bafba28983349b44fa579b397dac3df6b31bd4eea267762b6` |
| `vbmeta_b.img` | 131072 | `2a5e859771c9f958d2ed3766a23816a91500f58abaa45a94d95521f4c73beabe` |
| `vbmeta_system_b.img` | 131072 | `e8d57f69a6f12df8c2d3d86c9307aecc02c1c7939f0330dd612908024ac46ec5` |

为什么非留不可：仓库里原有的两组 Android 图都不是出厂状态。`retained\android-a-slot-captures-20261119\` 里的
`boot_a` 就是现在装机用的那颗 Android `boot_a`（`7c444a2d...`），`init_boot_a` 是 `56197797...`（打过 Magisk 的那份）；
`retained\backups\persistent-boot-20261128-092655-v3k3hmv5\` 同样只有 A 槽的工作图。
这份 F: 里的 `boot_a` `019be6f9...` 和 `init_boot_a` `e7df8655...` 是**未经我们改签/未打补丁的原图**，
而且整个 B 槽（`boot_b`/`init_boot_b`/`vendor_boot_b`/`dtbo_b`/`recovery_b`/`vbmeta_b`/`vbmeta_system_b`）此前没有采集过。
真要出厂级还原，缺的就是这几颗；`super`/`vendor`/`product` 这些大分区本来就没在这里，走官方 fastboot 包。

## 二、做法与结果

9 张图先复制到 `retained\backups\stock-dump-20261116\`，逐张对源/目标 SHA-256（9/9 相同，`bad: 0`），
再连 `MANIFEST.json`（名字/字节/哈希/校验位）一起入 retained；顺手留下的还有 `packages.txt` 和几份 0 字节的
`backup*.log`/`verify.log`，一共 17 个文件 0.42 GB。确认校验之后才删源目录，`F:\piano-backup` 整个不存在了，
F: 现有 1388.67 GiB 可用（此前是被这份备份加游戏目录塞满的）。

图本身按 `.gitignore` 不进库（`*.img`），仓库里只留这份带哈希的记录。
