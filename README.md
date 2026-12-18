# drivers_macos — Lenovo LOQ 15IRX9 (macOS Tahoe 26.7.3)

حزمة وإعدادات OpenCore متكاملة ومُختبرة فعلياً على لابتوب **Lenovo LOQ 15IRX9** لتشغيل **الكرتين معاً**، **الواي فاي**، **البلوتوث**، **الصوت**، **الماوس باد**، و**لوحة المفاتيح** على **macOS Tahoe 26.7.3 (Build 25G342)**.

---

## المواصفات والحالة المُختبرة (Tested Hardware)

| المكوّن | العتاد | التعريف / الحل | الحالة |
|---|---|---|---|
| **المعالج** | Intel Core i7-13650HX (13th Gen) | OpenCore + `CpuTopologyRebuild` | يعمل |
| **الشاشة الداخلية (iGPU)** | Intel UHD Graphics (`0xA78B`) | `WhateverXe 0.8.7` (معدّل بـ Xcode 26.5) + `WhateverXe-Graphics 0.4.6` + `AMFIAnchor` + رقع `AGDP` | **Metal 2 (`1536 MB`)** — `1920x1080` |
| **الكرت المنفصل (dGPU)** | NVIDIA GeForce RTX 3050 6GB (`0x25EC`) | `NullMoth 3.4.1` (`NVRM`, `NVAccel`, `NVRMFB`, `NVRMAGDC`, `NMTrust`) | **Metal 4 (`6 GB`)** — HDMI & Compute |
| **الواي فاي (Wi-Fi)** | Realtek RTL8852BE (`10EC:B852`) | `AirportRTW-Tahoe V2.3.3` على `IOSkywalkFamily` / `IO80211Family` الأصليين | يعمل مباشرةً |
| **البلوتوث (Bluetooth)** | Realtek RTL8852BE (`0BDA:4853`) | `RealtekBluetoothFirmware 1.0.0` + `RealtekBTPatcher 1.0.0` + `BlueToolFixup` | يعمل (`State: On`) |
| **الصوت (Audio)** | Intel Raptor Lake HDA (`8086:7A50`) | `SimpleHDA 1.0.3` (تعويض حذف `AppleHDA` في macOS 26) | سماعات + مايك + سلكي + HDMI |
| **الماوس باد (Trackpad)** | FocalTech `FTCS0038` (`PNP0C50`) | `SSDT-TPAD.aml` (`OSYS=0x07E4`) + `VoodooI2C 2.9.1` + `VoodooI2CHID` | يعمل بالكامل |
| **لوحة المفاتيح** | Lenovo / PS2 | `Arabic PC` + `Ctrl=Command` (النسخ/اللصق) + `Ctrl+Space` لتبديل اللغة + `PrtSc` للقطة الشاشة | يعمل |

> **مهم جداً:** يجب أن يكون خيار البيوس **Graphic Device = Dynamic Graphics** (وضع Discrete يوقف الإقلاع في هذا الطراز).

---

## التثبيت التلقائي بملف واحد (One-Click Install)

```bash
git clone https://github.com/iqshift/drivers_macos.git
cd drivers_macos
./INSTALL_ALL.command
```
*(أو اضغط مرتين على `INSTALL_ALL.command` من Finder)*.

يقوم `INSTALL_ALL.command` تلقائياً بـ:
1. تحميل حزم الرسوميات الكبيرة مع التحقق من بصمة SHA-256 (`WhateverXe-Graphics-0.4.6.pkg` و`nullmoth-nvidia-3.4.1.tar.gz`).
2. أخذ نسخة احتياطية من قسم EFI الحالي على سطح المكتب، ثم تثبيت مجلد `EFI/` الكامل.
3. تثبيت `WhateverXe-Graphics-0.4.6.pkg` (لتشغيل كرت Intel `Metal 2`).
4. تثبيت `NullMoth 3.4.1` (لتشغيل كرت RTX 3050 `Metal 4`).
5. إعادة بناء `AuxiliaryKernelExtensions.kc` بخيار `--no-authentication` ليعمل الكرتان معاً دون خطأ `0xdc008013`.
6. تطبيق إعدادات لوحة مفاتيح Lenovo (`Arabic PC`، `Ctrl+C/V`، `Ctrl+Space`، `PrtSc`) وتكبير الـ Dock.

---

## تفاصيل التعديلات التقنية والأوامر

### 1. إصلاح الشاشة السوداء لكرت Intel `0xA78B` (`WhateverXe-patch/`)
- في `WhateverXe` القياسي، كرت `0xA78B` (`RaptorLakeS / ADLS`) يرفض إضاءة الشاشة الداخلية عندما يبلّغ VBT أن `pwmPresent = 0`، كما أن `AGDP` في `MacBookPro16,2` قد يطفئ الشاشة.
- **الحل في [`WhateverXe-patch/whateverxe-0xA78B-edp.patch`](WhateverXe-patch/whateverxe-0xA78B-edp.patch):**
  - `kern_alderlake_s.hpp`: السماح بمنفذ eDP الداخلي (`out.panel = 1; out.excluded &= ~1U;`) متى كان `ports.panel.valid` صحيحاً.
  - `kern_xe.cpp`: عدم إرجاع `kIOReturnNotReady` في `wrapADLSLightUpEDP` عند غياب `PWM`، والرجوع إلى `orgADLSPanelBacklight` في `wrapADLSPanelBacklight`.
  - `config.plist`: إضافة رقعة `AppleGraphicsDevicePolicy` (`board-id` ← `board-ix`).

### 2. تشغيل الكرتين معاً (`AuxiliaryKernelExtensions.kc`)
عند إعادة بناء `AuxKC` يدوياً أو بعد أي تعديل في `/Library/Extensions`، استخدم `--no-authentication` حتى لا يرفض النظام تحميل `AppleIntelTGLGraphics*` (`0xdc008013`):
```bash
work=$(mktemp -d /Library/KernelCollections/.BothGPUs.XXXXXX)
args=(create -n aux -x -z -V release -r /Library/Extensions --allow-missing-kdk)
for kext in /Library/Extensions/*.kext; do [ -d "$kext" ] && args+=(-p "$kext"); done
sudo kmutil "${args[@]}" \
  -B /System/Library/KernelCollections/BootKernelExtensions.kc \
  -S /System/Library/KernelCollections/SystemKernelExtensions.kc \
  -A "$work/AuxiliaryKernelExtensions.kc" --no-authentication
sudo chmod 0644 "$work/AuxiliaryKernelExtensions.kc"
sudo mv -f "$work/AuxiliaryKernelExtensions.kc" /Library/KernelCollections/AuxiliaryKernelExtensions.kc
rm -rf "$work"
```

### 3. إصلاح الماوس باد (`ACPI-source/SSDT-TPAD.dsl`)
- دالة `TPAD._CRS` في `DSDT` لا تُرجع عنوان `I2CSerialBusV2 (0x38)` إذا كانت `OSYS < 0x07DC`.
- يقوم `SSDT-TPAD.aml` بتعيين `\OSYS = 0x07E4` على `_SB.PC00.I2C0.TPAD._INI` عند الإقلاع على Darwin، مما يسمح لـ `VoodooI2CHID` بالارتباط بـ `FTCS0038`.

### 4. الصوت والواي فاي والبلوتوث على macOS Tahoe 26
- **الصوت:** `SimpleHDA.kext` (`1.0.3`) مع `Kernel -> Quirks -> DisableLinkeditJettison = True` (وتعطيل `AppleALC.kext` لتفادي التعارض).
- **الواي فاي:** `AirportRTW-Tahoe.kext` (`2.3.3`) مع إبقاء `IOSkywalkFamily.kext` و`IO80211FamilyLegacy.kext` معطّلين.
- **البلوتوث:** `RealtekBluetoothFirmware.kext` + `BlueToolFixup.kext` + `RealtekBTPatcher.kext` (`1.0.0`) مع `-rtbtcompatbeta`.

### 5. لوحة مفاتيح Lenovo
- **النسخ واللصق:** `Ctrl` ↔ `Command`، `Alt` ↔ `Option`، `Win` ↔ `Control` عبر `hidutil` و[`Keyboard/com.lenovo.keyboard.plist`](Keyboard/com.lenovo.keyboard.plist).
- **تبديل اللغة:** `Ctrl + Space` (بين `Arabic PC` و`ABC`)، و`Alt + Space` لـ Spotlight.
- **لقطة الشاشة:** `PrtSc` ← شريط لقطة الشاشة (`F13` / shortcut `184`).

---

## أوامر التحقق بعد التثبيت
```bash
# فحص الكرتين وتسريع Metal
system_profiler SPDisplaysDataType

# فحص الصوت والبلوتوث والواي فاي
system_profiler SPAudioDataType
system_profiler SPBluetoothDataType
networksetup -listallhardwareports

# فحص الكيكستات المحملة
kmutil showloaded --list-only | grep -iE "whateverxe|tgl|nullmoth|simplehda|realtek|rtw|voodoo"
```

> **تنبيه حول التحديثات:** أوقف **Automatic Updates** في System Settings؛ أي تحديث لـ macOS يبدّل نواة النظام ويعطّل `AuxKC` حتى يُعاد بناؤه بالأمر أعلاه.
