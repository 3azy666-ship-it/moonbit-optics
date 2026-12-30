# MoonBit Optics 项目申报书

## 1. 项目名称

MoonBit Optics：Zemax `.zmx` 序列光学三维光线追迹、Seidel/Zernike/MTF 分析与 DLS 镜头优化库（模块名 `3azy666-ship-it/optics`）

## 2. 项目简介

MoonBit Optics 是面向**序列单构型球面/圆锥/偶次非球面光学系统**、用纯 MoonBit 编写的光线追迹分析、自动镜头优化与制造公差评估库及命令行工具。项目完整解析真实 Zemax OpticStudio 序列 `.zmx` 光学处方（无序兼容 `UNIT MM/CM/IN/METER` 与纯 MoonBit 原生 UTF-8/UTF-16 LE/BE BOM 解码，并对非序列等范围外指令严格 Fail-Closed 报错），内置 25 种公开三项 Sellmeier 玻璃与紫外/红外材料数据及 6 位 MIL 玻璃码支持，完成约化坐标 ABCD 高斯光学、复 `q` 参数高斯激光束传播、全波段三阶 Seidel 像差、三维圆锥/偶次非球面倾斜光线追迹、点列图/光扇/LSA/场曲、Noll Zernike 波前、单色与复色 2D FFT 衍射 MTF 与环围能量、Abeles 2×2 多层介质膜 Fresnel 透过率、阻尼最小二乘（DLS）优化及公差良率分析，输出六项物理守恒审计证书与离线 SVG/HTML/纯文本 `.rpt` 工程报告。核心支持 JS、Wasm-GC、Native 三个后端，基于 **`moonc >= 1.0.0-rc3`**，零第三方运行时依赖。

## 3. 项目方向与通用性说明

- **方向**：基础科学计算库 / 光学仿真与光子学工具库 / CI 审计工具。
- **通用性**：核心处方解析、Sellmeier 色散、ABCD/Seidel 求解、三维光线追迹与 DLS 优化内核不绑定特定镜头构型，可处理合规的序列（Sequential）单构型折射、反射、紫外/可见/红外及有限/无限共轭 `.zmx` 系统（仓库内置 Fraunhofer 双胶合、Cooke 三片镜、双高斯 6 片 f/2、Ritchey-Chrétien 望远镜、偶次非球面准直镜、1:1 对称有限共轭中继镜等 7 套公开基准，并覆盖商业 OpticStudio 头部格式、LWIR 锗热成像、MWIR 硅及 DUV 氟化钙镜头）。既可作为纯 MoonBit 外部依赖包嵌入 Wasm-GC/Native/JS 应用（含独立 `examples/public_consumer` 三后端验证），也可通过 `js/` 导出与 21 子命令 `tools/optics.cjs` Node CLI 接入自动化回归门禁。
- **生态查重与相邻包对比（2026-12-28 实查）**：检索本地 `mooncakes.io` 全量索引（**4,936 包**）与 GitHub `language:MoonBit` 公开仓库，未见同类面向真实 Zemax `.zmx` 处方的三维序列光线追迹、Seidel/Zernike/2D FFT MTF 像差分析与 DLS 镜头优化库；与现有光学/影像相邻包的核心边界对比如下：

| 相邻 Mooncakes 包 | 最新版本 | 核心定位 | 与 `3azy666-ship-it/optics` 的本质差异 |
| :--- | :--- | :--- | :--- |
| `lcyllp/moonbit-nlse-ssfm` | `0.1.0` | 非线性光纤脉冲传输（分步傅里叶 NLSE/SSFM） | 面向 1D 光纤导波非线性色散，不涉及 3D 成像镜头处方、光线追迹与像差优化 |
| `zc222er/thinfilm_tmm` | `0.1.2` | 1D 平面薄膜传输矩阵（TMM）仿真 | 仅针对平面膜层反射/透射；本项目将 Abeles 2×2 多层膜耦合进 3D 镜头各表面真实入射角以评估整镜透过率与相对照度 |
| `wyhjjkk/photonics` | `0.1.0` | 薄膜与波导传输矩阵法（TMM）库 | 聚焦集成光子波导/平面膜系，不提供 Zemax `.zmx` 解析、非球面追迹、Zernike/2D FFT MTF 或 DLS 镜头优化 |
| `molang163/moondng` | `0.5.1` | 相机 DNG/RAW 图像解码与显影 | 属于后处理传感器图像解码（EXIF/Bayer），不进行光学系统物理建模与像差仿真 |

## 4. 预期使用场景

1. **真实 Zemax `.zmx` 全链路分析、物理审计与多格式报告导出**
   导入 UTF-8 / UTF-16 LE/BE `.zmx` 文件（`MM/CM/IN/METER` 自动折算至毫米，库内支持 `LensSystem::from_zmx_bytes` 字节级原生解码）或通过 `--stdin` 管道传入处方，执行 `validate/analyze/lsa/field-curves/ray-fan/encircled-energy/poly-mtf/gaussian/transmission/through-focus/layout/spot/mtf-svg/aberration-svg/ray-fan-svg/report/rpt`。工具输出近轴焦距/后截距/出入瞳、Seidel 像差表、多视场点列图、完整 15 项 Noll Zernike 系数表、单/复色 2D FFT MTF、环围能量 `EE50/EE80/EE90`、Abeles 多层膜透过率及 `OpticsAuditCertificate` 守恒证书，并支持 `--out` + `--exclusive` 原子发布零依赖 5 类 SVG、离线 HTML（含 15 项 Zernike 表）与 ASCII `.rpt` 报告；审计通过退出码 `0`，输入/编码/碰撞/解析/校验错误返回 `2`，守恒审计或回归门禁失败返回 `3`。
2. **阻尼最小二乘（DLS）自动镜头优化与非球面设计**
   针对初始像差较大的球面系统或改型镜头，指定 `Curvature`、`Thickness`、`Conic`、`AsphereA4/A6/A8/A10` 变量与目标 EFL / 最小厚度约束后调用 `optimize_dls()` 或 `tools/optics.cjs optimize [--asphere]`。引擎通过列均衡 Levenberg-Marquardt（配合 PA=LU 迭代精化）收敛，内置 `cmd/optimize_demo` 实测同时演示 100mm f/4 初始双胶合镜平均 RMS 弥散斑由 `1885.49 um` 降至 `16.83 um`（改善 **`112.0x`**，`after_certified: true`）以及 f/2 熔融石英球面单透镜优化为 `Strehl = 0.99998` 的衍射极限偶次非球面镜（`after_certified: true`）。
3. **制造公差 RSS / 蒙特卡洛良率预估与设计变更 CI 门禁**
   在投产或提交处方变更前，调用 `run_tolerance_analysis()` 与 `run_monte_carlo_tolerance()`（支持可见/红外/紫外全波段折射率扰动、商业级/精密级规范、后截距补偿器与确定性 SplitMix64 种子，CLI 支持 `[trials] [seed] [spec_limit_rms_mm]`），输出降序敏感度清单、RSS/最坏情况估计及 P50/P90/P98 良率；再用 `compare_snapshots()` 或 `tools/optics.cjs diff` 按给定 EFL 漂移、RMS 增幅与 Strehl 退化三项容差执行 CI 合并门禁。

## 5. 拟实现的核心功能与验证边界（均已实现并通过验证）

- **真实 OpticStudio 序列输入、材料库与 Fail-Closed 物理预检**：解析标准 Zemax OpticStudio `.zmx` 序列处方，完整 order-independent 换算 `UNIT MM/CM/IN/METER` 长度单位（含曲率、厚度、孔径、入瞳、偏心、物高/近轴像高与偶次非球面 `A4..A10` 的 `scale^-(3,5,7,9)` 量纲折算至统一毫米基准），支持 `ENPD`/`FNUM`/`FLOA`/`OBNA`/`APTP 0..3`、`FTYP 0/1/2`、零权重 `WAVM` 过滤、自动半口径 `DIAM 0`、`CLAP`/`FLAP` 优先级、引号 `GLAS`、6 位 MIL 玻璃码（如 `517642`）、`GCRS`/`NSCD`/`COFN` 等商业元数据、多行 `NOTE` 无损 `to_zmx()` 往返及纯 MoonBit 原生 `from_zmx_bytes` UTF-8 / UTF-16 LE/BE BOM 解码；对非法参数（未知 `UNIT`、内部 `DISZ INFINITY`、非法 `PWAV`、负玻璃厚度、超透射波段不透明玻璃）及非目标外部特性（`MODE NSC`、`AFOC 1`、`TELE 1`、`MNUM > 1`、`FTYP >= 3`、环形/偏心/非圆遮拦、`GRIN`/`STAR`/`DIFF`/`TYPE COORDBRK`）在解析/校验期严格 Fail-Closed 报错（杜绝静默忽略或误导入后虚假认证）。
- **近轴、高斯光束与三维追迹**：约化坐标单模 ABCD（`det = 1`）近轴分析、精准出入瞳成像、一键近轴/最佳调焦求解及复 `q` 参数高斯激光束传播（含束腰、波前曲率、Gouy 相位、孔径截断比、`M^2` 与束参积守恒校验）；无除零奇点 Welford 三阶 Seidel（含圆锥 `k`、`A4` 项及可见/深紫外/红外自适应色差波段）；预计算 `TraceContext` 批追迹引擎与无分配 2D 牛顿物理光阑入瞳瞄准、Citardauq 圆锥求交叠加顶点分支判据 `1 - (1+k)cz >= 0`、保护牛顿法偶次非球面求交、3D 矢量 Snell/TIR/反射及元件偏心倾斜。
- **波前衍射、多层镀膜、优化、公差与可视化**：六边形瞳面点列图与闭式解析最佳像面；纵球差 LSA、有限光线 T/S 场曲（含倾斜/偏心双侧弧矢追迹）与畸变；s/p 偏振 Fresnel、单层 MgF2 及 Abeles 2×2 复特征矩阵任意多层介质膜（内置解析零反射双层 V-coat 与三层宽带增透膜 BBAR，玻璃-空气出射自动逆序）及相对照度；有理化无相消参考球 OPD、Householder QR 15 项 Noll Zernike、2D Radix-2 FFT 单色与复色衍射 MTF（含垂轴色差线性相位因子）、环围能量与单次追迹解析离焦 MTF；列均衡 DLS 优化器（支持 `A4..A10` 与 PA=LU 迭代精化）、OAT RSS 与确定性蒙特卡洛公差、六项物理守恒与全视场可达性审计证书、快照 Diff 及零依赖 SVG/离线 HTML/ASCII `.rpt` 报告。
- **工程验证与明确非目标边界（详表见 `VALIDATION.md`）**：三后端（JS / Wasm-GC / Native）**111 项** MoonBit 测试（含 16 项白盒守恒不变量、29 项真实 OpticStudio/UTF-16 字节解码/MIL 玻璃码/红外公差/深紫外/边界对抗测试与 4 项 `README.mbt.md` 可执行文档测试）在 **debug 与 `--release`** 双模式、`--deny-warn` 下全绿，且全仓非测试 `.mbt` 源码实现 **0 `unwrap()` / 0 `panic()` / 0 `abort()` / 0 `Err(_) => ()` / 0 `_ => ()`**；`tools/check-moonc-version.py` 强制 `moonc >= 1.0.0-rc3`、`tools/ci-package.py` 真实归档与 10 组恶意变异体拒绝门禁（含 OSI Apache-2.0 `LICENSE` SHA-256 与 `.moonignore` 排除 `verification/` 校验）、`tools/ci-consumers.py` 14 组全 21 子命令 CLI 契约检查（含 `--out --exclusive` 原子发布防覆盖与中文带空格路径跨 CWD 调用）、`tools/ci-public-consumer.py` 独立外部公有包消费者三后端验证全部通过；三后端全基准最大交叉偏差 `2.22e-16`；独立 Python+NumPy 对照全部 7 套基准近轴最大误差 `3.41e-13`、Seidel 最大误差 `6.25e-17`、3D 追迹最大误差 `1.14e-13`、复数 ABCD 高斯光束最大误差 `7.71e-14`、Abeles 2×2 BBAR 最大误差 `6.66e-16`、2D FFT 衍射 MTF 最大误差 `3.58e-06`、`UNIT CM/IN/METER` 与 `MM` 焦距误差 `0.000e+00 mm`；单镜发布版全链路耗时 `15.9–74.3 ms`（Native）/ `45.0–58.8 ms`（Wasm-GC，全 7 套合跑 `89.89 ms`）。
- **明确非目标边界（Non-Goals，超出本项目序列单构型几何/标量衍射定位的外部领域）**：非序列杂散光（NSC）、多重结构变焦（`MNUM > 1`）与坐标断点（`COORDBRK`）、无焦（`AFOC`）与物方远心（`TELE`）模式、吸收/金属复折射率薄膜与全偏振 Jones/Mueller 追迹、物理光学波束传播（POP）、渐变折射率（GRIN）与热致 `dn/dT` 无热化分析均不在本项目范围内，遇相关指令均显式报错而非静默降级。

## 6. 项目原创性说明

全部 `.zmx` 解析与序列化器、25 材料 Sellmeier 色散库、约化坐标 ABCD 与 Welford Seidel 求解器、三维非球面追迹与入瞳瞄准器、参考球 OPD/Zernike/2D FFT MTF/环围能量引擎、Abeles 2×2 多层膜与场曲分析、列均衡 DLS 优化器、蒙特卡洛公差、六项守恒审计及 SVG/HTML/`.rpt` 渲染器均为**原创 Clean-Room MoonBit 实现**，不拷贝或链接任何第三方光学引擎源码。

## 7. 依赖与参考项目说明

- **运行时依赖**：无第三方依赖（仅依赖标准库 `moonbitlang/core`）。
- **规范、公开材料常数与逐文件分发溯源**：公开 Zemax `.zmx` 序列关键字格式；经典光学教材公式（Welford 1986、Kidger 2001、Smith 2008、Spencer & Murty 1962、Noll 1976、Goodman 2005、Abelès 1950、Kogelnik & Li 1966、Schroeder 2000）与 Schott AG / Malitson / Dodge / Tatian / Barnes-Piltch / Salzberg-Villa 公开材料物理测量常数（仅编码不可版权化的 Sellmeier 物理系数，零拷贝任何 `.AGF`/`.zmx` 厂商文件）；全部 7 套基准 `.zmx`（6 套原创合成 + 1 套基于经典教材公开几何尺寸的原创 `.zmx` 编码）的逐文件溯源表与商业商标非关联声明完整载于仓库 `SOURCES.md` 与 `NOTICE`。
- **外部运行时与离线对照工具（未链接、未拷贝、未随包分发）**：`Node.js`（`MIT`，仅作为零 npm 依赖 CLI `tools/optics.cjs` 的外部运行时）、`Python 3`（PSF）+ `NumPy`（`BSD-3-Clause`，仅用于离线 `verification/verify_oracle.py`）。
- **本项目许可证**：`Apache-2.0`（根目录 `LICENSE` 为 OSI 官方 `https://www.apache.org/licenses/LICENSE-2.0.txt` 逐字节原文，11,358 B LF，CI 持续校验 SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`；子模块 `examples/public_consumer/moon.mod` 同步显式声明 `Apache-2.0`；附完整 `NOTICE` 与 `SOURCES.md`）。

## 8. GitHub 仓库与提交记录

- **仓库链接**：https://github.com/3azy666-ship-it/moonbit-optics
- **Mooncakes 包**：https://mooncakes.io/docs/3azy666-ship-it/optics （已实发 **`3azy666-ship-it/optics@0.3.3`**，支持 `moon add 3azy666-ship-it/optics@0.3.3`，`.moonignore` 严格排除离线 `verification/` 目录）
- **提交记录与 CI 证据**：`main` 分支具备清晰分阶段开发提交历史（28 个有效提交，无空提交或无意义拆分），内置完整 `.github/workflows/ci.yml`，在 **`moonc >= 1.0.0-rc3`** 下覆盖编译器下限门禁、格式与 `.mbti` 接口快照检查、三后端 111 项 debug 与 `--release` 测试、10 变异体打包与 `LICENSE` SHA-256 门禁、21 子命令 CLI 契约、独立外部公有包消费者、可执行示例、Python+NumPy 含 2D FFT MTF 独立对照与干净工作区断言。
