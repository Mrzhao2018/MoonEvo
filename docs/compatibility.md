# MoonEvo 1.1.0 兼容性与验收

[v1.1.0 发布说明](1.1.0.md) · [在线 Studio](https://mrzhao2018.github.io/MoonEvo/) · [正式版下载](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0)

Mooncakes 核心库 `0.1.1`、命令行和 Studio 均使用[评估引擎版本](../version.mbt) `1.1.0`。该版本也显示在 Studio 页脚和 `summary.json` 的 `version` 字段中。报告格式版本 `schema_version` 独立编号，当前为整数 1。

## 已验证范围

| 入口 | 验证环境 | 使用方式 |
|---|---|---|
| 命令行 | Windows x64、Linux、macOS | [从源码运行](../README.md#原生工具)，Windows x64 另有[便携包](portable.md) |
| Studio | Windows x64、支持 WasmGC 的 Edge | 单个 HTML 离线打开，使用 Web Worker |
| 核心库 | Native 和 WasmGC，moonc 1.0.0-rc3 | [Mooncakes 安装示例](../README.mbt.md)或[本地工作区](developers.md) |

在仓库根目录运行 `python validation/mooncakes.py` 可核对归档清单并验证包内示例。Windows 原生编译前可在 PowerShell 中执行 `. ./scripts/env.ps1`。

发布后可在两个独立临时项目中复核安装。以下命令均在 Native 和 WasmGC 上运行包内示例，检查引擎版本 `1.1.0` 和双机间距 RMSE 约 0.20 m。

- `python validation/mooncakes.py --registry` 指定安装 `Mrzhao2018/moonevo@0.1.1`。
- `python validation/mooncakes.py --latest` 省略版本号，检查默认安装的版本是否与当前仓库的 `moon.mod` 一致。

2026-12-28 在 Windows x64 上使用 `moonc 1.0.0-rc3+59b6157b9` 验证了上述两种安装方式。两个项目均解析到 [Mrzhao2018/moonevo 0.1.1](https://mooncakes.io/docs/Mrzhao2018/moonevo)，从注册表下载的 57 个文件与发布包逐字节一致。四次运行均输出引擎版本 `1.1.0`，间距 RMSE 为 `0.20000000000000007 m`。

另在独立项目中用 `evaluate_text` 读入单机 CSV。参考轨迹以 0.1 s 为间隔依次经过 (0,0,0)、(1,0,0)、(1,1,0)、(1,1,1)，估计轨迹各点平移 (0.3,0.4,0) m。两个后端的报告均为 `version = "1.1.0"`、`schema_version = 1`，4 帧全部有效，原始位置 RMSE 与预期的 0.50 m 相差小于 10⁻¹² m。

候选版 `1.1.0-rc.1` 在 Linux x86-64 云端另跑了 Native、WasmGC、Chromium 离线回归及[同机性能对照](1.1.0-rc.1.md)。便携包仅面向 Windows x64。浏览器单个输入文件上限为 16 MiB，另有机器人数量和样本预算限制。大文件建议使用命令行。

## 从 v1.0.0 升级

以下兼容检查以正式标签 `v1.0.0` 的源码和文件为基线，在 `1.1.0-rc.1` 阶段通过。

- 旧版 Studio 导出的单轨迹、编队和算法对比项目可逐项复算，另存并重新载入。两版都使用 `moonevo.project/1`。旧版不会保留新加的视图字段，请保留原件，避免用旧版覆盖含标注与选段的项目。
- [9 组混合版本的完整运行目录](../validation/release_compat.py)分别交给新旧 CLI 对比，生成的 `comparison.json` 一致。旧摘要可以省略评估起止时间。若提供这两个字段，新版会逐项核对样本端点。
- `trajectory_quality` 是新增的公共函数。`evaluate_stream` 新增可选命名参数 `segment_ns`，旧调用方式保持有效。旧版的 56 个核心测试在 Native 和 WasmGC 上均通过。输入校验变化见[升级说明](1.1.0-rc.1.md#升级与回退)。

## 数据接口

- 配置沿用 [v0.9 双机示例](../examples/pair.json)和[字段约定](methods.md)。程序构造的 Config 也检查输入描述、时钟、时间窗口和配准参数。传入解析好的 Pose 时，调用者须先应用时间偏移。
- 报告读取方先核对 schema_version，再按键读取字段，允许新增字段。纳秒时间戳以十进制字符串传递，避免 JavaScript 精度损失。指标的 total 包括无效样本，valid 为有效样本数。没有有效样本时统计量为 null。
- compare 需要同一运行的 summary.json 和 samples.csv。对每次运行分别核对参与对比的序列、帧数、内部时间轴、有效数和 RMSE。不同运行仍可使用不同评估窗口。配对方式须一致，插值还需相同的最大间隔，evo 近邻还需相同的查询侧。缺少 sync 的旧摘要只能彼此对比。统计核对不能证明两个文件来自同一实验，也不会核对未参与对比的指标。
- evaluate_stream 的 emit 接收表头和明细。后续计算或回调仍可能失败，持久化时建议先暂存，收到完整 Report 后再提交。使用 --no-samples 的目录无法用于 compare。
- [公共接口清单](../pkg.generated.mbti)在 CI 重新生成并核对。变更接口时需同步清单和调用示例。报告兼容性由[独立断言](../validation/contract.cjs)检查。

## 跨平台检查

[持续集成](../.github/workflows/native.yml)在 Windows、Ubuntu 和 macOS 上共用[同一组检查](../.github/actions/check-core/action.yml)。每个平台构建原生 CLI，运行 Native、WasmGC 和 MoonBit JS 后端测试，校验公共接口与 Mooncakes 本地归档，然后对照原生报告和浏览器计算模块。Edge 交互、Windows 便携包和 Python 数值对照仍在 Windows 上单独运行。

Linux 和 macOS 使用者可按 [README](../README.md#原生工具) 直接运行命令行示例。复现 CI 的报告检查另需 PowerShell 7 和 Node.js 22 或更新版本，在仓库根目录使用新的输出目录。

~~~sh
moon update
pwsh -File ./scripts/check.ps1 -Out out/core
node validation/contract.cjs out/core
moon test . --target wasm-gc
moon test browser --target wasm-gc --deny-warn
moon test browser/model --target js --deny-warn
moon build browser --target wasm-gc --release
node validation/wasm.cjs out/core
~~~

检查 `out/core/tracks/tracks.json` 时，`Full` 的 7 帧中仅第 3 秒偏差 1 m，全程 RMSE 为 √(1/7) m。`Partial` 缺少第 3 秒，故两条轨迹仅有 6 个共同位置样本。一步相对位移还应排除 2→3 秒和 3→4 秒两个区间，剩下 4 个共同样本。CI 逐项核对时间戳、缺测值、覆盖率和误差，防止跨过缺口计算相对位移。

## 公开数据回归

[公开轨迹工作流](../.github/workflows/public.yml) 可从 Actions 手动运行，推送 v 开头的标签或在 main 更新对应验证脚本时也会运行。它下载并校验固定版本的公开样本，检查七组轨迹与 evo 的数值一致性、时间配对、[完整输入的诊断建议](diagnostics-validation.md)、KITTI 分轴残差与尺度窗口，再断网回放 KITTI 和 EuRoC。main 还会复现 [MILUV 三机定位](miluv.md)，核对两组报告，并在断网的 Edge 中打开项目复算。工作流不使用个人实飞数据，不上传数据文件、项目或内嵌数据的 HTML。

## 从仓库根目录复现

使用 PowerShell 7、MoonBit、MSVC 和 Node.js。输出目录须为新目录。

~~~powershell
moon update
moon fmt --check
./scripts/check.ps1 -Out out/accept
moon info --target native
git diff --exit-code -I '^// Generated .*EDIT IT$' -- pkg.generated.mbti
moon test . --target wasm-gc
moon build browser --target wasm-gc --release
node validation/contract.cjs out/accept
node validation/wasm.cjs out/accept
node validation/labels.cjs out/accept/tetra/studio.html
node browser/build.cjs
./scripts/package.ps1 -Out out/portable -Stage out/release-files
npm install --no-save --ignore-scripts --no-audit --no-fund playwright-core@1.56.1
node validation/studio.cjs out/portable/MoonEvo-Studio.html
node validation/workspace.cjs out/portable/MoonEvo-Studio.html
node validation/slam.cjs out/portable/MoonEvo-Studio.html
node validation/race.cjs out/portable/MoonEvo-Studio.html
node validation/projects.cjs out/portable/MoonEvo-Studio.html
node validation/diagnostics.cjs out/portable/MoonEvo-Studio.html
node validation/segment.cjs out/portable/MoonEvo-Studio.html
node validation/annotations.cjs out/portable/MoonEvo-Studio.html
node validation/compare-segments.cjs out/portable/MoonEvo-Studio.html
node validation/benchmark.cjs
~~~

双机示例逐机配准后位置 RMSE 接近零，间距误差仍为 0.20 m。十机窄道示例在 4.60 s 出现 9 号机最大横向偏差。离线测试覆盖倍速切换、4,000 个共同样本、配置锁定、空配置报错和重新导入。
