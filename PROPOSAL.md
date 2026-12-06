# MoonBit Optics 项目申报书

## 1. 项目名称

MoonBit Optics：Zemax `.zmx` 兼容三维序列光线追迹、Seidel/Zernike/MTF 分析与 DLS 镜头优化库（模块名 `3azy666-ship-it/optics`）

## 2. 项目简介

MoonBit Optics 是用纯 MoonBit 编写的序列光学分析、自动镜头优化与制造公差评估库及命令行工具。项目解析标准 Zemax `.zmx` 光学处方，内置 25 种公开三项 Sellmeier 玻璃与红外材料数据，完成近轴 ABCD 高斯光学、三阶 Seidel 像差、三维圆锥/偶次非球面倾斜光线追迹、点列图/光扇/LSA/场曲、Noll Zernike 波前、2D FFT 衍射 MTF 与环围能量、Fresnel 镀膜透过率、阻尼最小二乘（DLS）优化及公差良率分析，输出六项物理守恒审计证书与离线 SVG/HTML 报告。核心支持 JS、Wasm-GC、Native 三个后端，基于 `moonc >= 1.0.0-rc1`，零第三方运行时依赖。

## 3. 项目方向与通用性说明

- **方向**：基础科学计算库 / 光学仿真与光子学工具库 / CI 审计工具。
- **通用性**：核心处方解析、Sellmeier 色散、ABCD/Seidel 求解、三维光线追迹与 DLS 优化内核不绑定特定镜头构型，可处理任意合规 `.zmx` 折射、反射及有限/无限共轭系统（仓库内置 Fraunhofer 双胶合、Cooke 三片镜、双高斯 6 片 f/2、Ritchey-Chrétien 望远镜、偶次非球面准直镜、1:1 对称有限共轭中继镜等 7 套公开基准）。既可作为纯 MoonBit 包嵌入 Wasm-GC 浏览器应用或原生服务，也可通过 `js/` 导出与 `tools/optics.cjs` Node CLI 接入自动化回归门禁与光学教学脚本。检索 `mooncakes.io`（4,130 包）与 GitHub 公开 MoonBit 仓库，生态中无同类几何/衍射光学分析与镜头优化包。

## 4. 预期使用场景

1. **Zemax `.zmx` 光学全链路分析、物理审计与报告导出**
   导入 `.zmx` 文件或通过 `--stdin` 管道传入处方后，调用 `LensSystem::from_zmx` 与 `analyze()`，或执行 `tools/optics.cjs analyze/lsa/field-curves/encircled-energy/transmission/through-focus/layout/spot/report`。工具输出近轴焦距/后截距/出入瞳、Seidel 像差表、多视场点列图、Zernike 系数、2D FFT MTF、环围能量 `EE50/EE80/EE90`、Fresnel 透过率及 `OpticsAuditCertificate` 守恒证书，并导出零依赖 SVG 光路/点列/像差图及单文件离线 HTML 报告；审计通过退出码 `0`，输入/UTF-8/IO 错误返回 `2`，守恒审计或回归门禁失败返回 `3`。
2. **阻尼最小二乘（DLS）自动镜头优化与非球面设计**
   针对初始像差较大的球面系统或改型镜头，指定 `Curvature`、`Thickness`、`Conic`、`AsphereA4/A6/A8` 变量与目标 EFL / 最小厚度约束后调用 `optimize_dls()` 或 `tools/optics.cjs optimize`。引擎通过 Jacobian 列均衡 Levenberg-Marquardt 迭代收敛，内置 `cmd/optimize_demo` 可将 100mm f/4 初始双胶合镜平均 RMS 弥散斑由 `1885.5 um` 降至 `17.1 um`（改善 `> 100x`），并可将 f/2 熔融石英球面单透镜优化为 `Strehl > 0.995` 的衍射极限非球面镜。
3. **制造公差 RSS / 蒙特卡洛良率预估与设计变更 CI 门禁**
   在投产或提交处方变更前，调用 `run_tolerance_analysis()` 与 `run_monte_carlo_tolerance()`（支持商业级/精密级规范、后截距补偿器与确定性种子），对半径百分比、厚度、折射率、偏心与倾斜输出降序敏感度清单、RSS/最坏情况估计及蒙特卡洛 P50/P90/P98 良率；再用 `compare_snapshots()` 或 `tools/optics.cjs diff` 按给定 EFL 漂移、RMS 增幅与 Strehl 退化容差执行 CI 合并门禁。

## 5. 拟实现的核心功能（均已实现并通过验证）

- **输入、材料库与预检**：解析标准 Zemax OpticStudio `.zmx` 顺序处方，完整换算 `UNIT MM/CM/IN/METER` 长度单位（含曲率、厚度、孔径、入瞳、偏心、有限物高/近轴像高与偶次非球面 `A4..A10` 的 `scale^-(3,5,7,9)` 量纲折算至统一毫米基准），支持 `ENPD`/`FNUM`/`FLOA`/`OBNA`、`FTYP 0/1/2`、零权重 `WAVM` 槽位过滤、自动半口径 `DIAM 0`、OpticStudio 元数据及 UTF-8 / UTF-16 LE/BE BOM，对不支持的 `UNIT`、`MODE NSC`、`AFOC 1`、`TELE 1`、`MNUM > 1`、环形/非圆遮拦与非零不支持 `PARM` 在解析期显式报错（杜绝误导入后虚假审计通过）；内置 25 种公开三项 Sellmeier 光学与红外材料（覆盖 0.2~18 um）及 `GLAS` 折射率/阿贝数自动回退，提供无损 `to_zmx()` 往返序列化。
- **近轴、高斯光束与三维追迹**：约化坐标单模 ABCD（`det = 1`）近轴分析、精准出入瞳成像、一键近轴/最佳调焦求解及复 `q` 参数高斯激光束传播（含束腰、波前曲率、Gouy 相位、孔径截断比与束参积守恒校验）；无除零奇点 Welford 三阶 Seidel（含圆锥 `k` 与 `A4` 项）与轴向/垂轴色差；预计算 `TraceContext` 批追迹引擎与无分配 2D 牛顿物理光阑入瞳瞄准、Citardauq 圆锥求交叠加顶点分支判据 `1 - (1+k)cz >= 0`、保护牛顿法偶次非球面求交、3D 矢量 Snell/TIR/反射及元件偏心倾斜。
- **波前衍射、多层镀膜、优化、公差与可视化**：六边形瞳面点列图与闭式解析最佳像面；纵球差 LSA、有限光线切向/弧矢场曲与畸变；s/p 偏振 Fresnel、单层 MgF2 及 Abeles 2×2 复特征矩阵任意多层介质膜（内置解析零反射双层 V-coat 与三层宽带增透膜 BBAR，玻璃-空气出射自动逆序）及相对照度；有理化无相消参考球 OPD、Householder QR 15 项 Noll Zernike、2D Radix-2 FFT 单色与复色衍射 MTF（含垂轴色差线性相位因子）、环围能量与单次追迹解析离焦 MTF；列均衡 DLS 优化器（支持 `A4..A10` 与 PA=LU 迭代精化）、OAT RSS 与确定性 SplitMix64 蒙特卡洛公差、六项物理守恒审计证书、快照 Diff 及零依赖 SVG（含光扇图）/HTML 报告。
- **验证与明确边界**：三后端（JS / Wasm-GC / Native）**62 项** MoonBit 测试（`--deny-warn`，含全 7 套基准的 `UNIT CM/IN/METER` 焦距与像差等价性及 OpticStudio 真实导出兼容性）、`moon fmt --check`、`moon info` `.mbti` 检查、`tools/ci_package_check.py` 归档检查及 15 子命令 Node CLI 集成测试（含 `poly-mtf`、`gaussian`、`--bbar`、`--stdin`、UTF-8/UTF-16 LE BOM、非法字节拒绝）全部通过；三后端全基准最大交叉偏差 `2.22e-16`；独立 Python+NumPy 对照全部 7 套基准近轴最大误差 `3.41e-13`、Seidel 最大误差 `6.25e-17`、3D 追迹最大误差 `1.14e-13`、复数 ABCD 高斯光束最大误差 `7.71e-14`、`UNIT CM` 与 `MM` 焦距误差 `0.000e+00 mm`。不支持非序列杂散光、吸收/金属复折射率薄膜与全偏振 Jones/Mueller 追迹、物理光学波束传播（POP）、渐变折射率（GRIN）与热致 `dn/dT` 无热化分析。

## 6. 项目原创性说明

全部 `.zmx` 解析与序列化器、25 材料 Sellmeier 色散库、约化坐标 ABCD 与 Welford Seidel 求解器、三维非球面追迹与入瞳瞄准器、参考球 OPD/Zernike/2D FFT MTF/环围能量引擎、Fresnel 镀膜与场曲分析、列均衡 DLS 优化器、蒙特卡洛公差、六项守恒审计及 SVG/HTML 渲染器均为**原创 Clean-Room MoonBit 实现**，不拷贝或链接任何第三方光学引擎源码。

## 7. 依赖与参考项目说明

- **运行时依赖**：无第三方依赖（仅依赖标准库 `moonbitlang/core`）。
- **规范与公开材料常数**：公开 Zemax `.zmx` 顺序关键字格式；经典光学教材公式（Welford 1986、Kidger 2001、Smith 2008、Spencer & Murty 1962、Noll 1976、Goodman 2005、Schroeder 2000）与 Schott AG / Malitson / Dodge / Tatian / Barnes-Piltch / Salzberg-Villa 公开材料 Sellmeier 常数，完整引用见仓库 `SOURCES.md`。
- **外部离线对照工具（未链接、未拷贝、未随包分发）**：`Python 3 + NumPy`（`verification/verify_oracle.py`）— 许可证：`BSD-3-Clause`。
- **本项目许可证**：`Apache-2.0`。

## 8. GitHub 仓库与提交记录

- **仓库链接**：https://github.com/3azy666-ship-it/moonbit-optics
- **提交记录**：`main` 分支具备清晰分阶段开发提交历史（无空提交或无意义拆分），内置完整 `.github/workflows/ci.yml` 三后端检查、测试、打包与 Python+NumPy 独立对照 CI 配置。
