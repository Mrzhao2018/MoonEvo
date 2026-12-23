# 轨迹读取优化实测

同一台 Windows 11 电脑（Ryzen 7 5800H），对比 MoonBit Native Release 的 70b57ef 和 2121aef。每档各跑三次，顺序为旧新、新旧、旧新。表中为独立进程总耗时中位数，含启动和读文件。未清空系统文件缓存，未绑定核心。[逐次计时和 RMSE](parser-runs.csv)

| 输入与任务 | 帧数 | 优化前 | 优化后 | 耗时下降 |
|---|---:|---:|---:|---:|
| TUM 配对 | 1 万 | 0.162 s | 0.089 s | 45.2% |
| TUM 配对 | 10 万 | 1.457 s | 0.718 s | 50.7% |
| TUM 配对 | 100 万 | 14.380 s | 6.991 s | 51.4% |
| TUM 常规 CLI | 1 万 | 0.278 s | 0.198 s | 28.6% |
| TUM 常规 CLI | 10 万 | 2.469 s | 1.712 s | 30.6% |
| TUM 常规 CLI | 100 万 | 24.641 s | 17.240 s | 30.0% |
| CSV 常规 CLI | 10 万 | 2.268 s | 1.743 s | 23.2% |

百万帧配对测试中，读取两份文件、构建位姿和校验时间戳从 10.033 s 降至 2.641 s。三项指标计算从 4.315 s 变为 4.309 s，差异很小。进程峰值工作集的中位数从 999.6 MiB 变为 999.4 MiB。主要收益来自准备阶段，内存占用基本没变。各列分别取中位数，分段之和与总耗时可能不同。

## 测了什么

- 配对测试用 bench --paired 计算原始 APE、相邻帧平移 RPE 和共享刚体配准后 APE。每帧对应参考、估计各一条记录。
- 常规 CLI 用 eval --no-samples，包含时间关联、诊断和报告，跳过逐样本导出。CSV 由同一组 10 万帧 TUM 数据转换而来，时间为整数纳秒，保留位姿文本和机器人编号 A。转换不计时。
- 每一档分别检查帧数及新旧三项 RMSE 完全相等。常规 CLI 另对首轮新旧报告逐文件比较字节。百万帧没有逐样本比对。
- 采用[上轮对照](evo-benchmark.md)的 50 Hz 合成轨迹。本轮只重测 MoonEvo。解析器复用字段切片，直接解析纳秒时间，并对有效数字和十进制分母均可精确表示的常见小数使用一次除法。科学计数法、较长小数等走标准库，其他数据的加速幅度会不同。

## Windows 复现

分别在 70b57ef 和 2121aef 的工作树根目录执行以下命令。将每次生成的两个可执行文件复制到独立目录，下面以 old、new 指代这两个目录。

~~~powershell
. ./scripts/env.ps1
moon update
moon build --target native --release
Get-Item _build/native/release/build/bench/bench.exe, _build/native/release/build/cmd/cmd.exe
~~~

回到包含[对比脚本](../validation/parser_perf.py)的仓库根目录，用新目录生成输入和报告。已有上轮 out/evo-v1 的三档输入时可跳过生成步骤，并把 out/parse-input 换成 out/evo-v1。

~~~powershell
python -m pip install -r validation/requirements.txt
python -c "from pathlib import Path; from validation.evo_perf import fixture; p=Path('out/parse-input'); p.mkdir(parents=True); [fixture(p/str(n), n) for n in (10000,100000,1000000)]"
python validation/parser_perf.py out/parse-input old new out/parser-ab 3
python validation/parser_perf.py out/parse-input old new out/parser-csv 3 --csv
~~~
