# MoonEvo v1.1.0 · MoonBit 开发指南 / Developer guide

## 从 Mooncakes 安装 / Install from Mooncakes

在已有 MoonBit 项目中运行 `moon add Mrzhao2018/moonevo@0.1.1`。从零开始可直接复制[空项目示例](../README.mbt.md)，在 Native 或 WasmGC 上运行。注册表提供根包和单元测试，CLI、Studio 和基准工具在 GitHub 仓库中构建。

Install the [library](https://mooncakes.io/docs/Mrzhao2018/moonevo) with `moon add Mrzhao2018/moonevo@0.1.1` in a MoonBit project. The [standalone example](../README.mbt.md) runs on Native and WasmGC. Build the CLI, Studio and benchmarks from the GitHub repository.

## 从源码接入 / Local workspace

Mooncakes 核心库 `0.1.1` 和 GitHub 标签 `v1.1.0` 的引擎版本都是 `1.1.0`。该标签的 `moon.mod` 仍声明模块版本 `0.1.0`，所以下面的工作区示例沿用 `0.1.0`，由 `moon work` 解析到本地源码。

Mooncakes library `0.1.1` and the GitHub tag `v1.1.0` both report engine version `1.1.0`. The tagged `moon.mod` still declares module version `0.1.0`, so the example below uses that version. The workspace resolves it to the local checkout.

若使用历史标签 `v1.0.0` 的本地源码，请在依赖和导入两处沿用该标签的 `mrzhao2018/moonevo`，依赖版本为 `1.0.0`。

在空目录克隆仓库，创建同级的 client 文件夹，将下面三个文件放入 client。这个例子使用本地源码，无需从包注册表安装 MoonEvo。

Clone the repository into a clean directory and create a sibling client folder. Save the three files below in client. The workspace resolves MoonEvo from source.

~~~powershell
git clone --branch v1.1.0 --depth 1 https://github.com/Mrzhao2018/MoonEvo.git MoonEvo
mkdir client
~~~

### client/moon.mod

~~~moonbit
name = "local/client"
import {
  "Mrzhao2018/moonevo@0.1.0",
}
~~~

### client/moon.pkg

~~~moonbit
import {
  "Mrzhao2018/moonevo" @e,
}
pkgtype(kind: "executable")
~~~

### client/main.mbt

~~~moonbit
fn main {
  let result = @e.evaluate_text(@e.pair(false), @e.pair(true)) catch {
    err => {
      println(err.to_string())
      return
    }
  }
  println(@e.VERSION)
  println(result.metrics["distance_abs:A|B"].rmse.unwrap())
}
~~~

在两者的父目录执行以下命令。Run from the directory containing MoonEvo and client.

~~~powershell
moon work init MoonEvo client
moon update
moon run client --target wasm-gc
~~~

首行输出引擎版本 `1.1.0`，第二行输出间距 RMSE，约为 0.20 米。两台机器人各向外偏了 0.10 米。分别配准会消除各自的平移，机间距离误差仍能反映队形变宽。

Expect engine version `1.1.0` on the first line and a separation RMSE of approximately 0.20 metres on the second. Each robot moves outwards by 0.10 m. Individual alignment can remove both translations. Separation error preserves the change in formation width.

## 选择接口 / Choosing an API

- `evaluate_text(ref, est)` 默认按参考侧编号排序，取首个编号作锚，精确匹配时间，不配准。CSV 首行为 `t_ns,robot_id,x,y,z,qx,qy,qz,qw`。TUM 两侧使用同一个 `tum_id="U"`，时间单位为秒。
- `config_json` 可传[配置文件](../examples/pair.json)的文本。每侧限一个输入，路径仅作来源标签。不能同时用 tum_id 或额外追溯文件。
- 多文件用 `decode` 校验配置，再对每一侧调用 `load_sources`，由调用者提供读取函数。用 `evaluate_stream` 计算，按需传入 `emit`，回调报错会中止计算。指标无有效样本时 RMSE 可能为空，处理外部数据时应先检查。
- `trajectory_quality(cfg, reference, estimate)` 返回完整输入的采样统计和预检建议。用 `evaluate_stream(..., segment_ns=(first, last))` 计算含首尾的评估片段，沿用原配准。详见[时间边界与诊断字段](methods.md)。
- [公共接口](../pkg.generated.mbti) · [可执行测试](../api_test.mbt) · [算法约定](methods.md)

By default, `evaluate_text` matches exact timestamps using the first sorted reference ID as anchor, without alignment. CSV uses nanoseconds, metres and xyzw quaternions. For TUM pass a shared `tum_id` and timestamps in seconds. Alternatively supply the contents of a configuration as `config_json`. Paths are labels only. Each side must contain one document and external trace files are unsupported.

For multiple files, call `decode`, provide a reader to `load_sources` for each side and pass the resulting maps to `evaluate_stream`. A failing `emit` callback stops evaluation. Handle missing RMSE values when evaluating arbitrary inputs.

## 性能复现 / Reproducing the benchmark

Windows x64，PowerShell 7，在仓库根目录执行，每次使用新目录。Run from the repository root with fresh output directories.

~~~powershell
./scripts/check.ps1 -Out out/check
./scripts/benchmark.ps1 -Out out/perf
./scripts/benchmark.ps1 -Out out/perf-lite -NoSamples
~~~

10 台 × 10,000 帧，45 个机对，原生 Release 独立进程各跑 3 次。表中为耗时与峰值工作集各自的中位数。[逐次结果](benchmark-v09.csv)

Ten robots, 10,000 frames each, all 45 pairs. Medians of three separate native release processes per mode. Peak working set is sampled on Windows. Results depend on hardware and disk throughput.

| CLI | 时间 / Time | 峰值工作集 / Peak MiB | samples.csv |
|---|---:|---:|---:|
| v0.8.0 | 6.132 s | 1277.2 | 303,043,863 B |
| v0.9.0 | 5.198 s | 148.8 | 303,043,863 B |
| v0.9.0 --no-samples | 2.598 s | 148.1 | — |

完整导出按块写入磁盘。输入、统计与图表仍占用内存。需要 compare 时保留明细。

Full export writes samples in chunks. Input, statistics and plots still consume memory as the dataset grows. Keep samples for compare.
