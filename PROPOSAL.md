# MoonBit Optics 项目申报书

## 1. 项目名称

MoonBit Optics：Zemax `.zmx` 兼容三维序列光线追迹、Seidel 像差、Zernike 波前、2D FFT 衍射 MTF 与阻尼最小二乘镜头优化引擎（模块名 `lenscraft/optics`，上传前可将命名空间替换为参赛者 GitHub ID）

## 2. 项目简介

MoonBit Optics 是用纯 MoonBit（`moonc >= 1.0.0-rc1`）实现的序列几何与物理衍射光学分析、自动镜头优化与公差审计引擎及命令行工具。项目解析标准 Zemax `.zmx` 光学处方文件（涵盖球面、圆锥非球面、偶次多项式非球面、反射镜、内孔径光阑及倾角/偏心微扰），内置 18 种 Schott/Malitson/Tatian 真实光学玻璃三项 Sellmeier 色散库，完成无奇点约化坐标 ABCD 近轴高斯光学、含非球面项的三阶 Seidel 与色差分解、精确三维倾斜光线追迹与迭代入瞳瞄准、多视场多波长点列图与解析最佳像面、参考球光程差（OPD）与 15 项 Noll Zernike 波前拟合、纯 MoonBit 2D Radix-2 FFT 衍射 PSF/MTF、列均衡 Levenberg-Marquardt 阻尼最小二乘（DLS）自动优化、ISO 风格公差敏感度与 RSS 预算分析、六大物理守恒审计证书（`OpticsAuditCertificate`）及零依赖 SVG/离线 HTML 光学工程报告。核心支持 JS、Wasm-GC、Native 三个后端，零 C FFI、零第三方运行时依赖。

## 3. 项目方向与通用性说明

- **方向**：基础科学计算库 / 光学仿真与光子学工程内核 / CI 设计回归门禁工具。
- **通用性**：核心处方解析、Sellmeier 色散、ABCD/Seidel 求解、三维追迹、波前衍射与 DLS 优化内核不绑定特定镜头类型，可统一处理折射式消色差双胶合镜、宽视场内光阑照相物镜（Cooke 三片镜、双高斯 6 片 f/2）、反射式双曲天文望远镜（Ritchey-Chrétien）与偶次非球面激光准直镜（仓库内置 6 套经典公开光学基准）。既可作为纯 MoonBit 包嵌入浏览器端 Wasm-GC 交互式镜头设计器或原生服务，也可通过 `js/` 导出与 `tools/optics.cjs` Node CLI 接入光学方案 CI 门禁与教学实验脚本。
- **生态稀缺性**：全量检索 `mooncakes.io`（4,130 个包）与 GitHub 全部公开 MoonBit 仓库，MoonBit 生态中无任何三维几何光学光线追迹、Seidel 像差、Zernike 波前、FFT MTF 或镜头优化库，本项目完整填补光子学与光学设计领域空白。

## 4. 预期使用场景

1. **Zemax `.zmx` 光学系统全链路评估与离线工程报告导出**
   导入任意合规 `.zmx` 镜头处方，调用 `LensSystem::from_zmx` 与 `analyze()`（或执行 `node tools/optics.cjs analyze/layout/spot/report`），毫秒级输出近轴焦距/后截距/F 数/出入瞳位置、逐面 Seidel 像差表、多视场点列图（含 Airy 斑对比）、Zernike 波前系数、2D FFT 衍射 MTF 曲线与独立物理守恒证书，并导出零依赖 2D 光学截面光路图 SVG、点列图 SVG、MTF SVG 及单文件离线 HTML 光学设计报告。
2. **列均衡 Levenberg-Marquardt 阻尼最小二乘（DLS）自动镜头优化**
   对初始像差严重或更换玻璃后的镜头指定曲率、厚度、圆锥系数及偶次非球面系数 `A4/A6/A8` 作为优化变量，配合目标焦距与正厚度边界约束调用 `optimize_dls()`。例如内置演示 `cmd/optimize_demo` 可将 100mm f/4 初始双胶合镜平均 RMS 弥散斑从 `1885.5 um` 压缩至 `~17 um`（改善 **>100 倍**），并可将 f/2 球面熔融石英单透镜自动优化为 Strehl `> 0.995` 的衍射极限非球面准直镜。
3. **制造公差 RSS 预算排序与光学变更 CI 自动化门禁**
   在投产或修改镜头结构前，调用 `run_tolerance_analysis()` 对全部光学面的半径百分比、中心厚度、折射率 $\Delta n$、偏心与倾斜执行商业级/精密级敏感度扫频（支持后截距补偿器），按 RMS 退化程度降序输出最敏感公差项与 RSS/最坏情况实测预估；通过 `compare_snapshots()` 或 `tools/optics.cjs diff` 对比基线与候选方案的 EFL 漂移、RMS 弥散斑变化与 Strehl 退化，以退出码 `0/2/3` 直接作为 CI 合并门禁。

## 5. 拟实现的核心功能（均已实现并通过验证）

- **标准输入、序列化与 18 种真实玻璃库**：支持标准 Zemax `.zmx` 关键字与 1-based 行号/关键字诊断、无损 `to_zmx()` 往返序列化、物理合法性预检；内置 18 种 Schott/Malitson/Tatian 真实三项 Sellmeier 玻璃与常见别名（`BK7`→`N-BK7`、`SILICA`→`FUSED-SILICA` 等），支持自定义 `Sellmeier` 与 `ModelGlass(nd, Vd)`、解析色散导数 `dn/dlambda`、群折射率 $n_g$、阿贝数 $V_d$ 与相对部分色散 $P_{g,F}$。
- **核心光学物理与三大数值攻关**：
  1. **圆锥曲面顶点分支判别（解决双曲镜幻影分支截交）**：在无相消 Citardauq 求根公式基础上增加精确顶点分支条件 $1 - (1+k)cz \ge 0$，彻底消除 Ritchey-Chrétien 双曲副镜（$1+k < 0$）第二页幻影交点与大曲率双高斯球面后半球误截交问题（由项目内置守恒审计自动发现并根治）。
  2. **跨数量级 Jacobian 列均衡 DLS 优化器**：在构成正规方程 $H = \hat{J}^T \hat{J}$ 前对 Jacobian 按列欧氏范数归一化，消除厚度（$10^1$）、曲率（$10^{-2}$）与高阶非球面系数 $A_4/A_6/A_8$（$10^{-5} \sim 10^{-11}$）混排导致的条件数平方病态（$\kappa(H)$ 由 $10^{14}$ 降至 $10^1$ 级）。
  3. **有理化参考球 OPD 与纯 MoonBit 2D Radix-2 FFT 衍射 MTF**：采用无相消有理化球面求交计算精确出瞳参考球光程差，经 Householder QR 最小二乘拟合 15 项 Noll 正交 Zernike 多项式，并基于 2 倍零填充纯 MoonBit 2D FFT 计算 PSF 与切向/弧矢 MTF。
- **六大物理守恒独立审计与全量验证**：`audit_system()` 独立核验处方合法性、3D 矢量 Snell/反射定律残差（`< 1e-15`）、Helmholtz 时间反演可逆性往返误差（`< 1e-13 mm`）、近轴 Lagrange 不变量守恒（`< 1e-14`）、极小孔径有限光线与 ABCD 近轴 EFL 一致性（`< 1e-11`）及 2D FFT Parseval 能量守恒（`< 1e-14`）。
- **验证数据与明确边界**：三后端（JS / Wasm-GC / Native）**40 项** MoonBit 单元测试（`--deny-warn`）、`moon fmt --check`、`moon info` `.mbti` 检查、`moon package --list` 及 Node CLI 集成测试全部通过；JS/Wasm-GC/Native 三后端全基准最大交叉偏差 **`2.22e-16`**（1 ULP）；独立 Clean-Room Python+NumPy 求解器对照全部 6 大经典光学基准，近轴最大误差 **`3.41e-13`**、Seidel 最大误差 **`6.25e-17`**、3D 倾斜光线追迹最大误差 **`1.14e-13`**。明确边界：不支持非序列杂散光追迹、偏振琼斯/穆勒薄膜镀膜、物理光学波束传播（POP）、梯度折射率（GRIN）及热力学 $dn/dT$ 无热化分析。

## 6. 项目原创性说明

全部 `.zmx` 解析与序列化器、Sellmeier 色散库、无奇点 ABCD/Seidel 求解器、三维非球面光线追迹与迭代入瞳瞄准器、参考球 OPD 与 Householder QR Zernike 拟合器、2D Radix-2 FFT PSF/MTF 引擎、列均衡 DLS 优化器、公差分析器、六大物理守恒审计证书及 SVG/HTML 渲染器均为**原创 Clean-Room MoonBit 实现**，不拷贝或链接任何第三方光学软件源码。

## 7. 依赖与参考项目说明

- **运行时依赖**：无第三方依赖（仅依赖标准库 `moonbitlang/core`）。
- **经典光学文献与公开材料常数**：Welford (1986)、Kidger (2001)、Smith (2008)、Spencer & Murty (1962)、Noll (1976)、Goodman (2005)、Schroeder (2000) 及 Schott AG / Malitson (1963, 1965) / Tatian (1984) 公开光学玻璃 Sellmeier 参数，完整引用见仓库 `SOURCES.md`。
- **外部离线对照工具（未链接、未拷贝、未随包分发）**：`Python 3 + NumPy`（`verification/verify_oracle.py`）— 许可证：`BSD-3-Clause`。
- **本项目许可证**：`Apache-2.0`。

## 8. 本地仓库与发布准备状态

- **本地路径**：`moonbit-optics/`（按要求保留在本地，未推送至 GitHub，未发布至 mooncakes.io）。
- **提交与 CI 配置**：本地 Git `main` 分支具备清晰分阶段开发提交历史，内置完整 `.github/workflows/ci.yml`（覆盖 `moonc >= 1.0.0-rc1`、格式化、`.mbti` 接口、三后端检查/测试/发布构建、`moon package --list` 打包验证、示例运行与 Python+NumPy 独立对照）。
