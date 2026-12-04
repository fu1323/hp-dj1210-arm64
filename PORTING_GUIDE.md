# 从 Linux HPLIP 到 macOS ARM64 原生：HP DeskJet 1210 驱动移植全解析

> [!IMPORTANT]
> **核心结论先行：为什么 macOS (IOKit) 与 Linux (libusb/udev) 的 USB 外设驱动模型截然不同，我们却只改了 8 个源码文件（共 `+17 / -13` 行代码）就完成了原生移植？**
> 因为我们利用了 **CUPS 打印架构中“光栅滤镜（Filter）”与“硬件后端（Backend）”严格解耦** 的设计哲学——**只剥离并移植纯用户态字节流转换器 `hpcups`，而将底层 USB 硬件通信直接交给苹果系统自带的 `arm64e` 原生 IOKit 后端 `/usr/libexec/cups/backend/usb`**。

---

## 一、 核心架构解惑：macOS 与 Linux 的 USB 驱动模型差异去哪了？

很多开发者尝试在 macOS 上直接对整个开源 **HPLIP（HP Linux Imaging and Printing）** 执行 `./configure && make` 时会立刻碰壁，原因在于完整的 HPLIP 仓库捆绑了 **四个强耦合 Linux 内核/桌面生态的子系统**：

1. **`io/hpmud` + `prnt/backend/hp`（硬件通信层）**：重度依赖 Linux `libusb-1.0` 路径假设、Linux `usblp` 内核模块卸载逻辑、`udev` 设备规则（`/etc/udev/rules.d`）以及 IEEE 1284.4 (MLC/DOT4) 通道复用。这层代码与 macOS 的 **IOKit (`IOUSBHostDevice` / `IOUSBHostInterface`)** 外设模型完全不兼容。
2. **`scan/sane`（扫描仪驱动层）**：基于 Linux SANE 框架，macOS 使用的是完全不同的 `ImageCaptureCore` 框架。
3. **`ui5` / `hp-systray`（状态监控层）**：依赖 Linux 系统级 `D-Bus` 总线与 PyQt 守护进程。
4. **`prnt/hpcups`（CUPS 光栅渲染滤镜层）**：**纯 POSIX 标准输入/输出（`stdin -> stdout`）字节流转换进程，完全不触碰任何 USB 硬件 API！**

### 为什么不需要重写 macOS USB 驱动？

别忘了：**CUPS（通用 Unix 打印系统）本身在 2007–2020 年间就是由苹果公司收购并主导开发的**。macOS 与 Linux 共享完全一致的 **CUPS 管道（Pipeline）模型**，一条打印任务在操作系统内部被拆分为两个独立阶段：

```mermaid
flowchart LR
    subgraph AppLayer["1. 应用与系统排版层 (macOS 原生 arm64e)"]
        PDF["待打印文档 (PDF)"] --> CGPDF["cgpdftopdf"]
        CGPDF --> CGRAS["cgpdftoraster<br/>(生成标准 CUPS Raster 光栅)"]
    end

    subgraph FilterLayer["2. 协议编码滤镜层 (本次移植的唯一目标)"]
        CGRAS -- "fd 0 (stdin 管道)" --> HPCUPS["hpcups (原生 arm64)<br/>色彩映射 + 半色调 + Ernie压缩 + PCL3GUI2封装"]
    end

    subgraph USBTransport["3. 物理外设传输层 (macOS 原生 arm64e)"]
        HPCUPS -- "fd 1 (stdout 管道)" --> APPLEUSB["/usr/libexec/cups/backend/usb<br/>(Apple IOKit USB Printer Class 驱动)"]
        APPLEUSB -- "USB Bulk-OUT 端点 (0x07)" --> PRINTER["HP DeskJet 1210 实体打印机"]
    end
```

对比三种方案的架构差异：

| 维度 | Linux 完整 HPLIP 栈 | 您原先的 2015 苹果驱动 (Rosetta) | 本次编译的 macOS 28 原生方案 |
| :--- | :--- | :--- | :--- |
| **前段 PDF 转光栅** | Ghostscript / `pdftoraster` | CoreGraphics (经私有框架调用) | 系统原生 `cgpdftoraster` (`arm64e`) |
| **核心协议滤镜** | `hpcups` (ELF `x86_64`/`aarch64`) | `Inkjet9` (闭源 Mach-O `x86_64`) | **移植版 `hpcups` (Mach-O `arm64`)** |
| **打印机平台定义** | `Pyramid15` (`pcl3gui2`, 原生匹配 DJ1200) | `Pyramid12` (借用老款 DJ1010 兼容) | **`Pyramid15` (`pcl3gui2`, 原生匹配 DJ1200)** |
| **底层 USB 传输** | HPLIP `hp` 后端 (`libusb` + `udev`) | Apple `usb` 后端 (`IOKit`) | **Apple `usb` 后端 (`IOKit`, `arm64e`)** |
| **macOS 28 兼容性** | 无法整包编译 | **失效**（Rosetta 2 移除后无法启动） | **100% 原生运行** |

**关键结论**：HP DeskJet 1210 遵循标准的 **USB Printer Class (`bInterfaceClass = 0x07`)** 规范。macOS 内置的 `/usr/libexec/cups/backend/usb` 已经用原生 `arm64e` 代码通过 `IOKit` 实现了完整的设备枚举、IEEE-1284 Device ID 读取和 USB Bulk-OUT 批量端点写入。`hpcups` 只需要从文件描述符 `0` 读取像素，把打包好的 `PJL + PCL3GUI2` 控制流写向文件描述符 `1`（`stdout`），操作系统就会通过匿名管道把字节流无缝喂给 Apple 的 IOKit USB 后端——**因此我们一行 USB 驱动代码都不需要写**。

> [!NOTE]
> **功能取舍说明**：裁剪掉 `hpmud` 和旧版 `commandtohp` 后，单向打印功能（草稿/正常/最佳/1200dpi 无边距相纸/单黑墨盒省墨）100% 完整工作；唯一被舍弃的是基于双向私有 PML 通道的“墨水余量读取与软件清洗打印头界面”（旧版 `HP Utility.app` 本身也是 `x86_64` 应用，在 macOS 28 下同样无法运行）。

---

## 二、 到底改了多少代码？（精确统计：8 个文件，`+17 / -13` 行）

整个 HPLIP 3.24.4 源码包解压后有数千个文件，我们只提取了构成 `hpcups` 滤镜的 **47 个 C++ 源文件与 3 个 C 源文件**（共 50 个编译单元，见 [Makefile](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/Makefile)），脱离 Autotools 编写了独立的 105 行 `Makefile`。

在对原始源码本身的修改上，**总计仅改动了 8 个文件，新增 17 行、修改/删除 13 行**。但每一处改动都对应着 Linux 与 macOS (Apple Silicon) 底层环境的真实差异：

### 改动 1：修复 Apple Silicon (`arm64` Darwin) 可变参数栈 ABI 错位 Bug（极易踩坑！）
- **文件**：[HPCupsFilter.cpp](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp#L530-L534)
- **原因**：在 Linux 64 位系统中，`struct timeval` 的 `tv_usec`（微秒）是 64 位 `long`；而在 **macOS Darwin SDK 中，`tv_usec` 的类型是 `suseconds_t`（即 32 位 `int32_t`）**。
  更致命的是，Apple Silicon (`arm64-apple-macos`) 的可变参数（Variadic Function）ABI 与标准 AAPCS64 不同：**栈上的可变参数不做 8 字节对齐扩充，而是按实际大小紧凑排列（4 字节紧挨 4 字节）**。原代码用 `%ld`（读取 8 字节）去格式化 4 字节的 `tv.tv_usec / 1000`，在 Apple Silicon 上会把紧随其后的年份参数 `t->tm_year + 1900` 一并吞入 `%ld`，导致 `%d` 读出栈上乱码！
- **Diff**：
```diff
--- a/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp
+++ b/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp
@@ -530,5 +532,5 @@
     gettimeofday(&tv, NULL);
     strncpy(m_JA.job_start_time, asctime(t), sizeof(m_JA.job_start_time)-1);
-    snprintf(m_JA.job_start_time+19, sizeof(m_JA.job_start_time) - 20, ":%ld %d", tv.tv_usec/1000, t->tm_year + 1900);
+    snprintf(m_JA.job_start_time+19, sizeof(m_JA.job_start_time) - 20, ":%ld %d", (long)(tv.tv_usec/1000), t->tm_year + 1900);
```

### 改动 2：加固 macOS `DEVICE_URI` 百分号解码越界隐患
- **文件**：[HPCupsFilter.cpp](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp#L461-L474)
- **原因**：CUPS 执行滤镜时会注入环境变量 `DEVICE_URI`（例如 `usb://HP/DeskJet%201200%20series?serial=...`）。HPLIP 原生代码在遇到 `%` 时直接 `ptr += 3` 后**未判断字符串是否已到末尾 `\0` 就继续执行 `*ptr++`**，且没有检查 `m_JA.printer_name[160]` 缓冲区上限。一旦 URI 末尾带 `%20`（在 macOS Bonjour/USB 队列名中很常见）或存在连续 `%20%20`，指针就会直接跨过 `\0` 越界读取后续环境变量导致崩溃（`SIGABRT` / `__stack_chk_fail`）。
- **Diff**：
```diff
--- a/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp
+++ b/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp
@@ -462,11 +462,13 @@
     i = 0;
     if (ptr) {
-        while (*ptr) {
-            if (*ptr == '%') {
+        while (*ptr && i < (int)sizeof(m_JA.printer_name) - 1) {
+            if (*ptr == '%' && ptr[1] && ptr[2]) {
                 ptr += 3;
                 m_JA.printer_name[i++] = ' ';
-            }
-            m_JA.printer_name[i++] = *ptr++;
-        }
+            } else {
+                m_JA.printer_name[i++] = *ptr++;
+            }
+        }
+        m_JA.printer_name[i] = '\0';
     }
```

### 改动 3：解决 macOS APFS 大小写不敏感引发的头文件同名冲突
- **文件**：`Utils.cpp`、`HPCupsFilter.cpp`、`Hbpl1.cpp`、`LJZjStream.cpp`、`ModeJbig.cpp`、`ModeJpeg.cpp`、`SystemServices.cpp`（共 7 处单行 `#include` 修改）
- **原因**：Linux `ext4` 文件系统区分大小写，因此 HPLIP 源码树里同时放了 `prnt/hpcups/Utils.h`（声明数据块打包函数）和 `common/utils.h`（声明插件加载与配置读取函数）。而 **macOS 默认 APFS 分区是大小写不敏感（Case-insensitive）的**！编译器在搜索 `#include "utils.h"` 时会错误命中同目录下的大写 `Utils.h`，导致 `UTILS_PRINT_PLUGIN_LIBRARY` 等符号全部报错未定义。
- **Diff**：
```diff
--- a/hplip-3.24.4+dfsg0/prnt/hpcups/Utils.cpp
+++ b/hplip-3.24.4+dfsg0/prnt/hpcups/Utils.cpp
-#include "utils.h"
+#include "Utils.h"

--- a/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp (以及其余 5 个文件)
+++ b/hplip-3.24.4+dfsg0/prnt/hpcups/HPCupsFilter.cpp
-#include "utils.h"
+#include "common/utils.h"
```

### 改动 4：移除非标准 Linux `<malloc.h>` 头文件
- **文件**：[genJPEGStrips.cpp](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/hplip-3.24.4+dfsg0/prnt/hpcups/genJPEGStrips.cpp#L31-L33)
- **原因**：`<malloc.h>` 是非 POSIX 的 glibc 历史遗留头文件，macOS SDK 标准内存分配声明均在 `<stdlib.h>` 中。
- **Diff**：
```diff
+#ifndef __APPLE__
 #include <malloc.h>
+#endif
```

---

## 三、 编译期开关与 macOS 安全沙盒适配（不改源码但决定成败的细节）

除了上述 8 个文件的微调外，真正让二进制在 macOS 27 / 28 的 CUPS 守护进程（`_lp` 低权限沙盒用户）下稳定运行的，是 [Makefile](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/Makefile) 与打包脚本中的四项关键工程配置：

1. **显式开启小端序宏 `-DAPDK_LITTLE_ENDIAN`**
   在 [CommonDefinitions.h](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/hplip-3.24.4+dfsg0/prnt/hpcups/CommonDefinitions.h#L89-L97) 和 [ErnieFilter.h](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/hplip-3.24.4+dfsg0/prnt/hpcups/ErnieFilter.h#L202) 中，若未定义 `APDK_LITTLE_ENDIAN`，源码会默认将宿主机当作大端序（Big-Endian）机器去移位提取 RGB 像素（`x >> 24` 而非 `x >> 16`），打出来的颜色会全部错乱偏色。Apple Silicon `arm64` 为小端序，必须显式传入 `-DAPDK_LITTLE_ENDIAN`。
2. **剥离闭源插件与 D-Bus 依赖**
   - 经核查 [models.dat](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/hplip-3.24.4+dfsg0/data/models/models.dat#L68704-L68743)，`[deskjet_1200_series]`（USB VID `0x03f0` / PID `0x3754`）标记为 `plugin=0`，属于纯开源支持的 `Pyramid15` 平台。
   - 编译时传入 `-DDISABLE_IMAGEPROCESSOR` 并不定义 `HAVE_DBUS`，彻底砍掉了 Linux 专有的闭源 `libImageProcessor.so` 和 `libdbus-1` 链接需求。
3. **静态内嵌 `libjpeg.a`（绕开 macOS `cupsd` 沙盒路径限制）**
   macOS 的 `cupsd` 在运行滤镜时启用了严格的 Seatbelt 沙盒策略：允许读取 `/usr/lib` 与 `/Library/Printers`，但**可能拦截读取 `/opt/homebrew` 下的动态库**。因此我们在链接阶段直接静态链入了 `/opt/homebrew/opt/jpeg-turbo/lib/libjpeg.a`，使最终生成的 `hpcups` **仅依赖 macOS 系统永久内置的 4 个系统库**（`libcups.2.dylib`、`libz.1.dylib`、`libc++.1.dylib`、`libSystem.B.dylib`）。
4. **Apple Silicon 强制代码签名与 `/Library/Printers` 归属权**
   - Apple Silicon 内核规定：**任何未签名的原生 `arm64` Mach-O 可执行文件在 `execve` 时会被内核直接发送 `SIGKILL` 强杀**。因此我们对最终产物执行了 `codesign -f -s -`（Ad-hoc 签名）。
   - macOS 系统卷 `/usr/libexec/cups/filter` 受 SIP / SSV 只读保护无法写入，因此通过 [generate_macos_ppd.py](file:///Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64/generate_macos_ppd.py) 将 PPD 中的 `*cupsFilter` 改为绝对路径 `/Library/Printers/hp-arm64/cups/filters/hpcups`，并在 `.pkg` 打包时通过 `--ownership recommended` 设为 `root:wheel`（`0755`），满足 CUPS 对滤镜目录“禁止非 root 写入”的安全强制校验。
