# MoonEvo · Windows x64

解压后，在 moonevo.exe 所在目录打开 PowerShell。无需安装 MoonBit。每次运行使用新的输出目录。

Extract the entire archive. Open PowerShell beside moonevo.exe and choose a new output directory for each run. No MoonBit installation is required.

~~~powershell
.\moonevo.exe --version
.\moonevo.exe --help
.\moonevo.exe eval --config examples/pair.json --out run
~~~

打开 run/report.md，核对双机间距误差是否为 0.20 m。双击 MoonEvo-Studio.html，在支持 WasmGC 的浏览器中导入 examples 下的两份 CSV，reference 为参考轨迹，estimate 为估计轨迹。

Open run/report.md and look for a 0.20 m separation error. Open MoonEvo-Studio.html in a WasmGC browser and load examples/reference.csv and examples/estimate.csv for interactive analysis.

大文件可在 eval 命令最后加 --no-samples。后续需要 compare 时请保留明细。

Append --no-samples to eval to skip the large sample table. Keep it for compare.

[Source and documentation](https://github.com/Mrzhao2018/MoonEvo)
