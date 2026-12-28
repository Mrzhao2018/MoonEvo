# MoonEvo · MoonBit library 0.1.0

[GitHub](https://github.com/Mrzhao2018/MoonEvo) · [Studio](https://mrzhao2018.github.io/MoonEvo/) · [Apache-2.0](https://github.com/Mrzhao2018/MoonEvo/blob/main/LICENSE)

MoonEvo 是用 MoonBit 编写的机器人轨迹评估库。可以测量位置与姿态误差、检查采样缺口，并用共享配准和机间距指标分析多机器人编队。

MoonEvo evaluates robot trajectories in MoonBit. Measure position and orientation errors, diagnose sampling gaps, and use shared alignment and pairwise distances to check formation geometry.

本包提供核心库 0.1.0，对应评估引擎 1.1.0-rc.1。命令行工具和 Studio 可从 GitHub 获取。

Library 0.1.0 uses evaluation engine 1.1.0-rc.1. The CLI and Studio are distributed separately on GitHub.

## 安装与验证 / Install and verify

在现有 MoonBit 工作区之外新建一个空目录，进入目录后创建以下三个文件。示例自带轨迹数据。

Start in an empty directory outside any MoonBit workspace. Create these three files. The example generates its own input trajectories.

**`moon.mod`**

```text
name = "local/pair_check"
```

**`moon.pkg`**

```text
import {
  "Mrzhao2018/moonevo" @e,
}
pkgtype(kind: "executable")
```

**`main.mbt`**

```text
fn main {
  let result = @e.evaluate_text(@e.pair(false), @e.pair(true)) catch {
    err => {
      println(err.to_string())
      return
    }
  }
  println(result.metrics["distance_abs:A|B"].rmse.unwrap())
}
```

在同一目录安装并运行。Install and run in the same directory.

```sh
moon update
moon add Mrzhao2018/moonevo@0.1.0
moon run . --target wasm-gc
```

## 验证结果 / Check the result

预期输出约 **0.20**。在全部 201 帧中，A 与 B 的参考间距为 1.00 m，估计间距为 1.20 m。即使各自的恒定偏移可被逐机配准消除，间距误差仍能反映队形变宽了 20 cm。

Expect approximately **0.20**. Across all 201 frames, robots A and B are 1.00 m apart in the reference and 1.20 m apart in the estimate. Individual alignment can remove each robot’s constant offset. The separation RMSE still captures the 20 cm increase.

## 使用自己的数据 / Use your own data

将两个 `pair` 调用替换为参考和估计 CSV 文本。表头为 `t_ns,robot_id,x,y,z`，可追加 `,qx,qy,qz,qw`。时间用整数纳秒，位置用米。默认按时间戳精确匹配。读取任意机对时，先检查指标是否存在、RMSE 是否有值。

Replace the two `pair` calls with reference and estimate CSV strings. Use the header `t_ns,robot_id,x,y,z`, optionally followed by `,qx,qy,qz,qw`. Timestamps are integer nanoseconds and positions are in metres. Matching is exact by default. For arbitrary inputs, check that the pair metric exists and its RMSE is available before unwrapping.

[算法与单位 / Methods and units](https://github.com/Mrzhao2018/MoonEvo/blob/376717da45bdbcf27f08dd56bd65dff45091160f/docs/methods.md) · [第三方声明 / Third-party notices](https://github.com/Mrzhao2018/MoonEvo/blob/main/NOTICE)
