# v0.1.0 本地验收记录

2026-12-23，Windows x64，AMD Ryzen 7 5800H。Moon 0.1.20261207 (454d7df)，moonc v1.0.0-rc2+ca74ebe6d，Visual Studio 2026 MSVC x64 14.52.37025。核心库无文件系统依赖，命令行使用 moonbitlang/x 0.5.10 的 fs。

## 可复现步骤

```powershell
./scripts/check.ps1 -Out out/release
$bin = './_build/native/release/build/cmd/moonevo.exe'
uv venv --python 3.10 .work/ref
uv pip install --python .work/ref/Scripts/python.exe -r validation/requirements.txt
.work/ref/Scripts/python.exe validation/verify.py $bin
./_build/native/release/build/bench/bench.exe .work/new-benchmark
```

重跑时指定新的输出目录。已有验证环境时跳过 uv 两行。验证器使用临时目录和固定随机种子 20261223。命令行和两组合成案例不调用 Python。

## 验收结果

- `moon fmt --check` 和 `moon check --target native --deny-warn` 通过。13 组原生测试（含 Studio 最近机对测试）通过，含公开接口测试、合成五场景、奇异和病态模板、镜像、极小尺度、缺帧、时钟边界、配对覆盖和 SVG 曲线存在性。
- 双机 201 帧。逐机、共享、机间距离绝对误差的 RMSE 分别为 4.19×10⁻¹⁶、0.10000000000000053、0.20000000000000007 m。共同旋转平移对照、RPE 测试通过。
- 十机 400 帧。9 号的 0.12 m 异常首次出现在 5.00 s，末次出现在 6.95 s。压平时实测秩 2，目标秩 3。17–18 s 缺领机，留出有效 380 帧，未受影响的 1、7 机对有效 400 帧。
- Python 3.10、NumPy 2.2.6、SciPy 1.15.3、evo 1.38.0。用 65 个非平凡姿态的 TUM 样本，步长 3，evo 平移 APE 最大差 0，RPE 最大差 4.44×10⁻¹⁵ m。NumPy 与 MoonBit 的旋转矩阵、平移和对齐后误差最大差均小于 7×10⁻¹⁵。合成仿射残差最大差小于 7×10⁻¹⁶ m。比较容差为绝对 1e−8 加相对 1e−8。
- 在同一台电脑的全新临时目录里，不复制原有构建目录、私有飞行数据或原项目，使用已安装的编译器和依赖缓存重建。公开演示和外部参考验证通过。远端 CI 尚未触发。
- 命令行验证覆盖非空输出目录、无效配置、非法 TUM 和正常结果，检查 XML、JSON、CSV 一致性。合成 SVG 经渲染查看。

## 性能

Release 原生构建，每组 3 次，中位数，毫秒。输入文本预先生成。第二阶段包含逐行生成 CSV 到内存，第三阶段包含序列化报告、渲染 SVG 和写入四个文件。计时使用系统毫秒时钟。见 [原始记录](benchmark.csv)。

| 规模 | 解析 | 计算和构造逐帧表 | 渲染与写盘 |
|---|---:|---:|---:|
| 10 机 × 320 帧 | 13 | 98 | 27 |
| 10 机 × 10000 帧 | 409 | 2970 | 868 |

测试覆盖全部 45 个机对，不执行 SE(3) 拟合。大样本逐帧表约 183 MB，建议明确指定 pairs。v0.1 CLI 把整表留在内存。v0.9 已改为分块导出，见[新版端到端测试](developers.md)。基准目录是专用临时目录，内部三次写入同名文件。

## 已遇到的问题和边界

- Windows 上只设置 GCC 时，原生运行库在编译时要求 MSVC。脚本加载 Visual Studio 的 x64 工具环境，仅作用于当前进程。
- MoonBit 默认的可选值序列化会省略部分字段或生成单元素数组。摘要和配准参数现在显式编码不可用数值为 null 并保留原因或退化警告。
- 静态图的参考轨迹键一度与计算层不一致。已统一并加入自动检查，复核参考虚线和估计实线可见。
- v0.1 验收时只实测 Windows native。该版本无插值、Sim(3)、在线时钟推断或原始 JSONL 通用适配器。实飞适配只针对已核验的单次导出，其他批次需要重新核对任务配置、阶段和数据来源。
- 本项目采用 Apache-2.0。moonbitlang/x 模块声明 Apache-2.0。Python evo 的 GPLv3 实现仅作为外部验证程序使用。合成轨迹由本项目生成，原始实验和本地导出不随公开示例提供。
