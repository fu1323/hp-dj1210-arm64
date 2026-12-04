#!/usr/bin/env python3
import gzip
import os
import re
import shutil

BASE_DIR = "/Users/fuchunming/.gemini/antigravity/scratch/hp-dj1210-arm64"
SRC_PPD = os.path.join(BASE_DIR, "build/ppd/hp-deskjet_1200_series.ppd")
OUT_PPD = os.path.join(BASE_DIR, "dist/HP DeskJet 1200 Series ARM64.ppd")
ROOT_DIR = os.path.join(BASE_DIR, "dist/root")

FILTER_DEST_REL = "Library/Printers/hp-arm64/cups/filters/hpcups"
ICON_DEST_REL = "Library/Printers/hp-arm64/Icons/HP_DeskJet_1200.icns"
PPD_DEST_REL = "Library/Printers/PPDs/Contents/Resources/HP DeskJet 1200 Series ARM64.ppd.gz"

with open(SRC_PPD, "r", encoding="utf-8") as f:
    ppd = f.read()

# Keep LanguageEncoding as ISOLatin1 for English base PPD (CUPS spec requirement; *zh_CN.* lines use UTF-8)
ppd = ppd.replace('*PCFileName: "hp-deskjet_1200_series.ppd"', '*PCFileName: "HPDJ1210.PPD"')
ppd = ppd.replace(
    '*Product: "(HP Deskjet Ink Advantage 1200)"',
    '*Product: "(HP Deskjet Ink Advantage 1200)"\n*Product: "(HP DeskJet 1210)"\n*Product: "(HP DeskJet 1200 series)"'
)
ppd = ppd.replace('*ShortNickName: "HP Deskjet 1200 Series hpijs"', '*ShortNickName: "HP DeskJet 1200/1210 ARM64"')
ppd = ppd.replace(
    '*NickName: "HP Deskjet 1200 Series, hpcups 3.24.4"',
    '*NickName: "HP DeskJet 1200/1210 Series (ARM64 Native, hpcups 3.24.4)"'
)
ppd = ppd.replace(
    '*cupsFilter: "application/vnd.cups-raster 0 hpcups"',
    f'*cupsFilter: "application/vnd.cups-raster 0 /{FILTER_DEST_REL}"\n*APPrinterIconPath: "/{ICON_DEST_REL}"'
)
ppd = ppd.replace('*cupsLanguages: "en"', '*cupsLanguages: "zh_CN"')

for key in ("DefaultPageSize", "DefaultPageRegion", "DefaultImageableArea", "DefaultPaperDimension"):
    ppd = ppd.replace(f"*{key}: Letter", f"*{key}: A4")

zh_lines = [
    "",
    "*% Simplified Chinese (zh_CN) Localization",
    '*zh_CN.Translation Manufacturer/HP: ""',
    '*zh_CN.Translation ModelName/HP DeskJet 1200/1210 Series (ARM64): ""',
    '*zh_CN.Translation ShortNickName/HP DeskJet 1200/1210 ARM64: ""',
    '*zh_CN.Translation NickName/HP DeskJet 1200/1210 Series (ARM64 原生驱动, hpcups 3.24.4): ""',
    '*zh_CN.Translation General/通用: ""',
    '*zh_CN.Translation PageSize/纸张大小: ""',
    '*zh_CN.Translation PageRegion/纸张大小: ""',
    '*zh_CN.Translation ColorModel/色彩模式: ""',
    '*zh_CN.ColorModel RGB/彩色: ""',
    '*zh_CN.ColorModel CMYGray/高质量灰度 (复合黑): ""',
    '*zh_CN.ColorModel KGray/仅黑墨打印 (黑白省墨): ""',
    '*zh_CN.Translation MediaType/介质类型: ""',
    '*zh_CN.MediaType Plain/普通纸: ""',
    '*zh_CN.MediaType Glossy/HP 相纸: ""',
    '*zh_CN.MediaType CoatedBrochure/HP 哑光宣传册或专业纸: ""',
    '*zh_CN.MediaType CoatedMatte/HP 哑光演示文稿纸: ""',
    '*zh_CN.MediaType BrochureGlosy/HP 高光宣传册或专业纸: ""',
    '*zh_CN.MediaType FastGlossy/其他喷墨相纸: ""',
    '*zh_CN.MediaType Coated/其他哑光喷墨纸: ""',
    '*zh_CN.MediaType Brochure/其他高光喷墨纸: ""',
    '*zh_CN.Translation OutputMode/打印质量: ""',
    '*zh_CN.OutputMode Normal/正常 (600 dpi): ""',
    '*zh_CN.OutputMode FastDraft/快速草稿 (300 dpi): ""',
    '*zh_CN.OutputMode Best/最佳 (600 dpi 精细): ""',
    '*zh_CN.OutputMode Photo/高分辨率照片 (1200 dpi): ""',
    '*zh_CN.Translation InputSlot/纸张来源: ""',
    '*zh_CN.InputSlot Upper/主进纸盒: ""',
]

page_size_zh = {
    "A4": "A4 (210x297 毫米)",
    "A4.FB": "A4 无边距 (210x297 毫米)",
    "A5": "A5 (148x210 毫米)",
    "A5.FB": "A5 无边距 (148x210 毫米)",
    "A6": "A6 (105x148 毫米)",
    "A6.FB": "A6 无边距 (105x148 毫米)",
    "B5": "ISO B5 (176x250 毫米)",
    "JB5": "JIS B5 (182x257 毫米)",
    "JB5.FB": "JIS B5 无边距 (182x257 毫米)",
    "Letter": "美式信纸 Letter (8.5x11 英寸)",
    "Letter.FB": "美式信纸无边距 (8.5x11 英寸)",
    "Legal": "美式法律纸 Legal (8.5x14 英寸)",
    "Executive": "行政纸 Executive (7.25x10.5 英寸)",
    "Photo4x6": "6 寸相纸 (4x6 英寸)",
    "Photo4x6.FB": "6 寸相纸无边距 (4x6 英寸)",
    "Photo5x7": "7 寸相纸 (5x7 英寸)",
    "Photo5x7.FB": "7 寸相纸无边距 (5x7 英寸)",
    "Photo2L": "2L 相纸 (127x178 毫米)",
    "Photo2L.FB": "2L 相纸无边距 (127x178 毫米)",
    "Photo8x10": "8x10 英寸相纸",
    "8x10.FB": "8x10 英寸无边距相纸",
    "Photo3x5": "5 寸相纸 (3x5 英寸)",
    "Photo3x5.FB": "5 寸相纸无边距 (3x5 英寸)",
    "Hagaki": "日式明信片 Hagaki (100x148 毫米)",
    "Hagaki.FB": "日式明信片无边距 (100x148 毫米)",
    "EnvDL": "DL 信封 (110x220 毫米)",
    "EnvC5": "C5 信封 (162x229 毫米)",
    "EnvC6": "C6 信封 (114x162 毫米)",
    "Env10": "10 号信封 (4.125x9.5 英寸)",
}

for m in re.finditer(r'^\*PageSize\s+([^\s/]+)/([^:]+):', ppd, flags=re.MULTILINE):
    code, label = m.group(1), m.group(2)
    zh_label = page_size_zh.get(code, label)
    zh_lines.append(f'*zh_CN.PageSize {code}/{zh_label}: ""')
    zh_lines.append(f'*zh_CN.PageRegion {code}/{zh_label}: ""')

ppd = ppd.rstrip() + "\n" + "\n".join(zh_lines) + "\n"

if os.path.exists(ROOT_DIR):
    shutil.rmtree(ROOT_DIR)

os.makedirs(os.path.dirname(OUT_PPD), exist_ok=True)
with open(OUT_PPD, "w", encoding="utf-8") as f:
    f.write(ppd)

for rel in (FILTER_DEST_REL, ICON_DEST_REL, PPD_DEST_REL):
    os.makedirs(os.path.join(ROOT_DIR, os.path.dirname(rel)), exist_ok=True)

shutil.copy2(os.path.join(BASE_DIR, "build/hpcups"), os.path.join(ROOT_DIR, FILTER_DEST_REL))
os.chmod(os.path.join(ROOT_DIR, FILTER_DEST_REL), 0o755)

icon_src = "/Library/Printers/hp/cups/Inkjet9.driver/Contents/Resources/PrinterIcons/1010.icns"
if os.path.exists(icon_src):
    shutil.copy2(icon_src, os.path.join(ROOT_DIR, ICON_DEST_REL))
    os.chmod(os.path.join(ROOT_DIR, ICON_DEST_REL), 0o644)

with gzip.open(os.path.join(ROOT_DIR, PPD_DEST_REL), "wb", compresslevel=9) as gz:
    gz.write(ppd.encode("utf-8"))
os.chmod(os.path.join(ROOT_DIR, PPD_DEST_REL), 0o644)

print("Generated PPD and staged root successfully.")
