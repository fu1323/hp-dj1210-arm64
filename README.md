# HP DeskJet 1200 / 1210 macOS ARM64 原生 CUPS 驱动
[说明手册](/PORTING_GUIDE.md)

针对 macOS 28 移除 Rosetta 2 后苹果 2015 款旧版惠普驱动（`Inkjet9.driver`，`x86_64` 架构）无法运行的问题，本项目基于惠普官方开源 **HPLIP 3.24.4 (`hpcups`)** 源码移植并编译了纯正的 **Apple Silicon (`arm64`) 原生 CUPS 光栅滤镜**与专用中文 PPD 驱动。

## 核心特性
- **100% 原生 `arm64` 架构**：全打印链路（`cgpdftopdf` -> `cgpdftoraster` -> `hpcups` -> `usb` 后端）均为原生 Apple Silicon 代码，彻底告别 Rosetta 2。
- **零外部第三方动态库依赖**：静态链接 `libjpeg-turbo`，运行期仅依赖 macOS 系统自带的 `/usr/lib/libcups.2.dylib`、`/usr/lib/libz.1.dylib`、`/usr/lib/libc++.1.dylib` 与 `libSystem.B.dylib`，兼容 macOS CUPS 沙盒环境，后续升级系统或清理 Homebrew 均不受影响。
- **原生匹配 HP DeskJet 1210 (`Pyramid15` / `pcl3gui2`)**：无需再借用 2015 年的 DeskJet 1010 (`Pyramid12`) 替代驱动，直接采用 HPLIP 官方针对 DeskJet 1200/1210 系列的 `Pyramid15` 平台配置（`plugin=0`，无需任何闭源插件）。
- **独立安装目录 `/Library/Printers/hp-arm64`**：与旧版 `/Library/Printers/hp` 完全隔离，升级 macOS 28 前后即使删除旧版 x86_64 惠普驱动目录也不受影响。
- **完整简体中文打印面板**：默认 A4 纸张，支持快速草稿 (300 dpi)、正常 (600 dpi)、最佳 (600 dpi)、高分辨率无边距照片 (1200 dpi) 以及彩色 / 复合黑灰度 / **仅黑墨省墨打印**。

## 安装方法

### 方式一：一键安装并自动切换现有 `HP_DeskJet_1200_series` 队列（推荐）


该脚本会自动：
1. 安装 `/Library/Printers/hp-arm64/cups/filters/hpcups` 及图标、PPD 文件；
2. 备份您现有的 `/etc/cups/ppd/HP_DeskJet_1200_series.ppd` 为 `.x86_64.bak`；
3. 将 `HP_DeskJet_1200_series` 队列无缝切换为新的 ARM64 原生驱动。

### 方式二：图形界面双击安装 `.pkg`（适合重装系统或 macOS 28 全新安装）
1. 双击打开 `dist/HP-DeskJet-1210-ARM64-Driver.pkg` 按提示完成安装（无需强制解包，无架构限制脚本）。
2. 打开 **系统设置 -> 打印机与扫描仪**，选中或重新添加 **HP DeskJet 1200 series**，在驱动列表（“使用” -> “选择软件...”）中选择：
   **`HP DeskJet 1200/1210 Series (ARM64 原生驱动, hpcups 3.24.4)`**

## 关键移植修复说明（供后续自行重新编译参考）
在项目根目录直接执行 `make` 即可重新编译 `build/hpcups`，执行 `python3 generate_macos_ppd.py` 可重新生成 PPD：
1. **Apple Silicon 小端序宏**：显式开启 `-DAPDK_LITTLE_ENDIAN`，确保 RGB 通道提取与 Ernie 压缩字节序正确。
2. **Darwin `arm64` 可变参数 ABI 修复**：修复 `HPCupsFilter.cpp:532` 中 `tv.tv_usec`（macOS 下为 32 位 `suseconds_t`）传入 `%ld` 导致后续年份参数栈偏移错乱的问题。
3. **APFS 大小写不敏感头文件冲突修复**：区分 `prnt/hpcups/Utils.h` 与 `common/utils.h`，避免 APFS 默认大小写不敏感引起符号未定义。
4. **移除 Linux 专属依赖**：开启 `-DDISABLE_IMAGEPROCESSOR` 并省略 D-Bus，移除 `genJPEGStrips.cpp` 中的 `<malloc.h>`。
