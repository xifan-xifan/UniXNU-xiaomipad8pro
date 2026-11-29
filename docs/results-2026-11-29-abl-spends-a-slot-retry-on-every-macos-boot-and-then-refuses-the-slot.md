# 2026-11-29 晚上(11)半：ABL 每启动一次就扣一次 slot-retry-count，扣光把槽标成 unbootable，机器从此等在 fastboot

## 一、现象

`ul30-cold2` 这一发 `shutdown -r` 之后没有再回 macOS。主机侧看到的是：

```
23:19:xx  fastboot devices        -> 7ccdd855  fastboot
          current-slot          : a
          slot-successful:a     : no
          slot-retry-count:a    : 0
          slot-unbootable:a     : yes
```

槽被标成 unbootable 之后 ABL 不再尝试引导，串口也没有菜单，机器就一直待在 fastboot，直到有人从主机碰它。
ul29 那轮"第二次硬复位没有自己回到 macOS，八分钟不自己启动条目"（晚上(9) 结果 §二.1）就是同一件事，当时只记了现象和
`slot-retry-count:a` 在往下扣的怀疑，这次把它坐实了。

## 二、这一轮读到的数

| 时刻 | 读到的 | 当时在做什么 |
| --- | --- | --- |
| 22:36:30 | `retry:a = 2`、`successful:a = no` | ul30 写 ESP 之前（`esp-write-round.ps1` phase 2 顺手记的） |
| 23:19 | `retry:a = 0`、`unbootable:a = yes` | `ul30-cold2` 起不来之后 |
| `--set-active=a` 之后 | `retry:a = 7`、`unbootable:a = no`、`successful:a` 仍 `no` | 把机器救回 macOS |

22:36 到 23:19 之间这台机器起过三次：`22:53:08`（ul30 第一次）、`23:01` 的 `ul30-cold1`、`23:06` 的 `ul30-cold2`——
正好是 2 扣到 0 再被标 unbootable。`successful:a` 我们这一路全是 `no`：macOS 不会去标它，只有 Android 起来那一趟会标
（切换轮里回程之前的 Android 就是干这个的，见 HANDOFF 对 ul29 写入前置的记录）。晚上(9) 那份结果记的 `20:49 retry 是 6`
和 20:47:33 日志里的 `retry 0` 对不上，两处读数都留在原地，别拿其中一个去推翻另一个。

机制层面能说的是：**ABL 在自己的持久数据里维护这个计数，macOS 这边既不读也不写它**，所以每一发纯 macOS 启动都在花
这份预算；花光就 `unbootable=yes`。这是无人值守的硬约束，不是偶发。

## 三、这一轮怎么处理的，以及写进工具里的规矩

- 现场：`fastboot --set-active=a` 把 `retry:a` 恢复到 7、`unbootable:a` 清掉，`fastboot reboot` 回 macOS；
  分区一个字节没动，ESP 还是 `ul30-audio9.img` `d87195f0…`，`ul30-cold1` 的标记随后照旧读回。
- 工具：[tooling/native/cold-boot-round.ps1](../tooling/native/cold-boot-round.ps1) 加了一道兜底（`f1a44f30`）——
  串口抓取到点了还没有 `piano-boot-guard: healthy`，而机器又正好在 fastboot 应答，就记 pre/post、`--set-active=a`、
  `fastboot reboot`，再等 200 s 读标记。以后这类停顿不该再等人。

## 四、还没做的两件事

1. **让 macOS 自己把槽标成 successful** 才是根治：这需要 ABL 持久数据里那套 slot 状态的确切位置和写法（现在只知道
   `retry`/`successful`/`unbootable` 三个 getvar 名字）。在拿到之前，无人值守要么定期插一趟 Android 回程（切换轮自带），
   要么靠上面那道兜底。
2. 兜底只在冷启动轮子里。硬复位轮子（`tooling/native/hard-reset-round.ps1`）还没接这道检查，下一轮硬复位之前补上。
