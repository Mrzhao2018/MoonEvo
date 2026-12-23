# 参与开发

问题报告请附 MoonBit 版本、平台、最小复现命令、预期结果和实际结果。优先用合成数据，勿提交私人日志、设备标识或未获许可的数据。

改动数值方法时，请注明坐标系、单位、时间配对和统计分母，并提供可手算的测试或独立实现对照。修复缺陷时尽量先加复现测试。提交前运行 `moon fmt` 和 `./scripts/check.ps1`。独立对照见 [验证说明](docs/validation.md)。

## 来源与 AI 辅助

- 本项目在 MoonBit 中实现刚体配准和仿射分析。平移 APE、RPE 的定义参考 [evo](https://github.com/MichaelGrupp/evo/wiki/Metrics)。Python evo 和 NumPy 仅用于独立数值比较。
- 应用背景来自作者的 [Crazyflie 编队控制项目](https://github.com/Mrzhao2018/crazyflie_re)。公开实验使用本项目生成的合成数据。
- 首次公开基线使用 OpenAI Codex 辅助方案讨论、代码生成、编译排错、测试、数值验证和文档编写。自动化对照的输入与误差界限可在 [验证程序](validation/verify.py) 查看。项目维护者负责技术决策、审阅与发布。
- 贡献请遵循 [Apache-2.0](LICENSE)，说明新增代码、算法和数据的来源及授权范围。
