# MoonEvo 1.1.0 · Windows x64

[v1.1.0 下载](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0) · [SHA-256 校验值](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/SHA256SUMS.txt) · [在线 Studio](https://mrzhao2018.github.io/MoonEvo/)

请保留旧项目原件。在 Studio 1.0 中另存 1.1 项目会丢失标注与选段。可在新版中单独导出标注 JSON。

Keep the original project. Saving a 1.1 project in Studio 1.0 drops annotations and the selected segment.

在 Studio 页脚点击“第三方许可与声明”，可离线查看 moonbitlang/core 的完整 Apache-2.0 许可和 NOTICE。便携包内另附 NOTICE 以及 third_party/moonbitlang-core 下的 LICENSE、NOTICE 和 VERSION。

解压后，在 moonevo.exe 所在目录打开 PowerShell。无需安装 MoonBit。每次运行使用新的输出目录。

Extract the entire archive. Open PowerShell beside moonevo.exe and choose a new output directory for each run. No MoonBit installation is required.

双击 MoonEvo-Studio.html，在首页导入参考和估计文件。也可以点击“浏览案例”，选十机窄道，再点击顶部“演示导览”。动画在 4.60 秒暂停。依次查看机间矩阵、同步对照和结论，导出 Markdown 摘要。

试用数据诊断时，打开“浏览案例 → 采样时差还是动作滞后？”，点击“数据诊断 → 定位缺口”。估计侧的最长间隔为 548 ms，240 帧中有 230 帧有效。导入本地数据时可先用“检查数据”核对成员、采样和时间范围。

在首页选择“算法对比”，确认格式为 TUM 格式，使用 examples/tracks/truth.tum 作为参考，同时选择 full.tum 和 partial.tum 作为估计。在逐帧误差图中横向拖选可单独评价该路段，保留全程配准参数。“科研报告”提供对比表与三种 SVG 图表。

完成本地分析后，点击“实验项目”，填写名称和备注，选择“加入项目 → 下载项目”。项目文件含原始数据，关闭页面前请下载并妥善保管。下次从“实验项目 → 打开项目文件”恢复，点击“复算”或勾选 2–4 次兼容的轨迹或编队实验进行对比。

Open MoonEvo-Studio.html and import your files, or open the corridor in 浏览案例 and select 演示导览. The replay pauses at 4.60 s. Follow the highlighted buttons to inspect the matrix, compare runs and export the findings.

~~~powershell
.\moonevo.exe --version
.\moonevo.exe --help
.\moonevo.exe eval --config examples/pair.json --out run
.\moonevo.exe compare-tracks --config examples/tracks/job.json --out tracks
~~~

打开 `tracks/scores.csv` 比较各算法的覆盖率、有效帧 RMSE 和共同帧 RMSE。逐帧结果在 `tracks/tracks.json` 中。

核对 `--version` 输出为 `1.1.0`。打开 `run/report.md`，核对双机间距误差是否为 0.20 m。双击 MoonEvo-Studio.html，在支持 WasmGC 的浏览器中导入 examples 下的两份 CSV，reference 为参考轨迹，estimate 为估计轨迹。

Open run/report.md and look for a 0.20 m separation error. Open MoonEvo-Studio.html in a WasmGC browser and load examples/reference.csv and examples/estimate.csv for interactive analysis.

大文件可在 eval 命令最后加 --no-samples。后续需要 compare 时请保留明细。

Append --no-samples to eval to skip the large sample table. Keep it for compare.

[Release notes](https://github.com/Mrzhao2018/MoonEvo/blob/v1.1.0/docs/1.1.0.md) · [Source and documentation](https://github.com/Mrzhao2018/MoonEvo/tree/v1.1.0)
