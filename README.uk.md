# nethunter-kmods — функції ядра Kali NetHunter для Nothing Phone (3)

*[In English →](README.md)*

Модуль Magisk / KernelSU, що додає до **Nothing Phone (3)** функції рівня ядра, потрібні Kali NetHunter, — **без заміни ядра**. Зовнішній USB Wi-Fi (monitor mode + injection), USB Bluetooth, **вбудований** Bluetooth і monitor mode Wi-Fi телефона (а також injection на вбудованому Wi-Fi через необов'язковий другий модуль), USB-serial, USB-net і CAN реалізовані як завантажувані модулі ядра плюс кілька userspace-утиліт, усе зібране під стокове ядро Google GKI.

> **Пристрій:** Nothing Phone (3) (кодова назва *Metroid*, платформа `sun`)
> **Прошивка:** перезбирається і переперевіряється під кожну збірку Nothing OS. Останній реліз [`v1.5`](../../releases/latest) — під **C5.0-261127-1550** (ядро `ab16146939`); перший реліз був під C5.0-260924-2115 (ядро `ab15756704`, на якій уперше встановлено наведені нижче цифри звірки).
> Після оновлення Nothing OS, що змінює збірку ядра, модулі треба перезібрати — див. [Збірка з джерел](#збірка-з-джерел).

---

## Чому модулі, а не кастомне ядро

Це ядро Android 15+ GKI з `CONFIG_MODULE_SIG_PROTECT=y`. Власні модулі Google в `system_dlkm` (bluetooth, can, usbnet, zram…) підписані ключем саме цієї збірки Google. Ядро з іншим ключем вважатиме їх непідписаними, а непідписаним модулям заборонено користуватися «захищеними» символами (`kernel/module/main.c`), тож Bluetooth, CAN, USB-мережа і zram перестали б вантажитись. Постачання драйверів NetHunter **як модулів, що вантажаться у незмінене ядро Google**, повністю це оминає.

Сумісність доведена на реальних артефактах, а не «на око»:

| Перевірка | Результат |
|---|---|
| Ядро в стоковому `boot.img` vs збірка Google CI `ab15756704` | побайтово ідентичне |
| Конфіг ядра (`/proc/config.gz`) відтворено з вихідників ACK `@f0987337fa35` | ідентичний (крім рядка версії компілятора) |
| KMI: CRC усіх 9535 експортованих символів vmlinux + GKI-модулів після додавання драйверів | **0 розбіжностей** з `Module.symvers` Google |
| Wi-Fi стек Qualcomm (`cfg80211.ko`, `mac80211.ko` з `vendor_dlkm` пристрою) | CRC збігаються: 111/111 і 74/74 |
| Симуляція правил завантаження GKI (`resolve_symbol()`, protected exports, дублікати) для кожного модуля | **69/69 проходять** |
| Те саме для ядра NetHunter (варіант B), з CRC: `gki/`, стокова частина і модулі Google поверх наших батьківських копій | **114/114 проходять** |

Ключова знахідка: `cfg80211`/`mac80211` на пристрої — Qualcomm, а не Google. Заголовки збігаються з ACK, але конфіг інший: `CONFIG_NL80211_TESTMODE=y` (інакше CRC `wiphy_new_nm`/`ieee80211_alloc_hw_nm` не збігаються і драйвери не вантажаться) і `CONFIG_MAC80211_RC_MINSTREL` **вимкнено** (у mac80211 Qualcomm немає rate control, тож USB-адаптери не стартують). Тому `minstrel_ht` зібрано окремим модулем і зроблено типовим при завантаженні. Джерело для звірки: [NothingOSS/android_kernel_msm-6.6_nothing_sm8735](https://github.com/NothingOSS/android_kernel_msm-6.6_nothing_sm8735), гілка `sm8735/b/mr`, `arch/arm64/configs/vendor/sun_perf.config`.

**Необов'язковий варіант B — власне ядро NetHunter.** Те, чого модуль на стоковому ядрі дати не може (System V IPC для PostgreSQL і бази Metasploit, CAN ISO-TP/J1939, BNEP, USB RNDIS/QMI/MBIM, RNDIS-гаджет, старі USB Wi-Fi AR9170/ZD1211/Broadcom 4320), дає власне boot-ядро: те саме ядро Google, зібране з того самого коміту ACK і стокового конфігу, з KMI, ідентичним збірці Google. Модуль лишається тим самим і сам вмикає ці функції, коли працює це ядро — див. [Варіант B](#варіант-b-власне-ядро-nethunter-необовязково).

---

## Стан функцій

Позначки: ✅ перевірено наживо на пристрої · 🟡 зібрано й вантажиться, із залізом не перевіряли · ❌ неможливо на стоковому ядрі.

### Працює

| Функція | Стан | Примітка |
|---|---|---|
| 69 драйверів вантажаться у стокове ядро | ✅ | `loaded=69 failed=0` при старті (разом із новими `zd1201`, `rtl8192cu`, `ath6kl`), без помилок ядра |
| Вбудований Bluetooth як Linux `hci0` (`nh-bt` + `nh-btbridge`) | ✅ | класичне сканування + LE; працює під SELinux Enforcing |
| **Monitor mode** вбудованого Wi-Fi (`nh-wlan`) | ✅ | захоплення на 2.4/5 ГГц, перемикання каналів; зі стоковим драйвером лише приймання |
| **Packet injection** на вбудованому Wi-Fi (`nh-wlan-driver`) | ✅ | перезібраний драйвер Wi-Fi, що підміняється автоматично після старту, **ядро так само стокове**: `aireplay-ng --test` 30/30 на 2.4 і 5 ГГц, deauth і захоплення WPA2 handshake на 5 ГГц, рівне приймання в моніторі — див. [wlan-inject](wlan-inject/README.uk.md) |
| Зовнішній USB Wi-Fi: Atheros AR9271 (перевірено на TP-Link TL-WN722N **v1**) | ✅ | `ath9k_htc` вантажиться при підключенні, прошивка `htc_9271` підхоплюється, з'являється `wlan1`; monitor mode, `aireplay-ng --test` 30/30 на моїй точці; deauth і повний WPA2 4-way handshake захоплено на власній мережі |
| USB-клавіатура і миша `nh-hid` (`/dev/hidg0`, `/dev/hidg1`, дескриптори android-keyboard-gadget) | ✅ | ноутбук бачить обидва пристрої, натискання і рух миші доходять; лишаються при зміні USB-режиму; `--app <пакет>` дає доступ лише цьому застосунку (інші uid отримують відмову) |
| USB Arsenal: HID клавіатура+миша, mass storage, ACM, ECM | ✅ | USB-функції визначаються хостом (гаджет зі стокового ядра) |
| Фікс 32-бітного busybox NetHunter (`nh-fix-nethunter`) | ✅ | 64-бітному пристрою потрібен 64-бітний busybox; застосовується щозавантаження |
| Фікс `su: unknown user root` у NetHunter | ✅ | команди з `su` тепер працюють з NetHunter Terminal |
| Custom Commands монітора wlan0 | ✅ | переписані на виклик `nh-wlan` |

### Зібрано, із залізом ще не перевірено (🟡)

Інші зовнішні USB Wi-Fi адаптери (усі чипсети нижче, крім AR9271), USB Bluetooth-донгли, USB-serial/UART адаптери, CAN-адаптери, USB-Ethernet. Драйвери і 92 файли прошивок у модулі є, їх просто ще не випробувано на реальному залізі.

**Підтримувані USB Wi-Fi адаптери:**

| Чипсет | Драйвер | Популярні адаптери |
|---|---|---|
| Atheros AR9271 / AR7010 | `ath9k_htc` | Alfa AWUS036NHA, TP-Link TL-WN722N **v1** — ✅ *перевірено* |
| Ralink RT3070/3572/5370/5572 | `rt2800usb` | Alfa AWUS036NH/NEH, Panda PAU05/09 |
| Ralink RT2501/2573 | `rt73usb`, `rt2500usb` | старі Alfa/Edimax |
| Realtek RTL8187L | `rtl8187` | Alfa AWUS036H |
| MediaTek MT7610U / MT7612U | `mt76x0u` / `mt76x2u` | Alfa AWUS036ACHM / AWUS036ACM |
| MediaTek MT7921AU | `mt7921u` | Alfa AWUS036AXML (Wi-Fi 6E) |
| MediaTek MT7601U / MT7663U | `mt7601u` / `mt7663u` | дешеві MT7601 донгли |
| Realtek RTL8812AU/8814AU/8188EUS | `8812au` / `8814au` / `8188eu` (out-of-tree) | Alfa AWUS036ACH / AWUS1900, TL-WN722N v2/v3 |
| Realtek RTL8822BU/8821CU/8723DU, 8xxx | `rtw88_*u`, `rtl8xxxu` | TP-Link Archer T3U/T2U |
| Realtek RTL8188CUS/8192CU | `rtl8xxxu` (типово) або `rtl8192cu` | nano-донгли RTL8188CUS (Edimax EW-7811Un) |
| Atheros AR6004 (USB) | `ath6kl_usb` | FullMAC: лише клієнт, без monitor mode |
| ZyDAS ZD1201 | `zd1201` | старі 802.11b-донгли; прошивку кладете самі (нижче) |
| Atheros AR9170, ZyDAS ZD1211/ZD1211B, Broadcom 4320 (RNDIS) | `carl9170`, `zd1211rw`, `rndis_wlan` | **лише з ядром NetHunter** ([варіант B](#варіант-b-власне-ядро-nethunter-необовязково)) |

**Який адаптер узяти:** Alfa **AWUS036ACM** (MT7612U) або **AWUS036ACHM** (MT7610U) — драйвери в ядрі, стабільний monitor + injection, 2.4/5 ГГц. Для 2.4 ГГц і максимальної сумісності з інструментами — **AWUS036NHA** (AR9271).

**RTL8188CUS/8192CU:** `rtl8xxxu` і `rtl8192cu` мають 60 спільних USB ID, а адаптер бере драйвер, що завантажився першим: для цих 60 це `rtl8xxxu`, як і до появи `rtl8192cu`. Ще 12 ID знає лише `rtl8192cu` — такі адаптери одразу йдуть до нього. Переключити адаптер на `rtl8192cu` — спершу знайти його інтерфейс (вигляду `1-1:1.0`):

```bash
ls /sys/bus/usb/drivers/rtl8xxxu/ | grep :
```

```bash
echo 1-1:1.0 > /sys/bus/usb/drivers/rtl8xxxu/unbind; echo 1-1:1.0 > /sys/bus/usb/drivers/rtl8192cu/bind
```

**ZD1201:** прошивки немає в linux-firmware, а архів проєкту не вказує ліцензії, тож модуль її не постачає. Візьміть `zd1201-0.14-fw.tar.gz` з [linux-lc100020](https://sourceforge.net/projects/linux-lc100020/files/) і покладіть `zd1201.fw` (та `zd1201-ap.fw` для режиму точки доступу) у `/data/adb/modules/nethunter-kmods/firmware/`.

**Із зовнішнім адаптером:** працюйте на `wlan1` і не чіпайте `wlan0` — не запускайте `airmon-ng check kill`, він може вимкнути власний Wi-Fi телефона. Поки `airodump-ng` тримає канал, запускайте `aireplay-ng` з `--ignore-negative-one`, інакше він чекає бікона на «channel -1» і нічого не надсилає.

### Неможливо на стоковому ядрі (❌) — це дає ядро NetHunter

| Функція | Причина на стоковому ядрі | Обхід на стоку | З ядром NetHunter ([варіант B](#варіант-b-власне-ядро-nethunter-необовязково)) |
|---|---|---|---|
| PostgreSQL для БД Metasploit (`CONFIG_SYSVIPC`) | у стоковому ядрі вимкнено; просте вмикання змінює `task_struct` → ламає KMI і всі вендорські модулі | msfconsole без БД, або БД на іншій машині | ✅ вбудовано, KMI той самий (поля SysV — у запасних слотах `task_struct`); PostgreSQL 18 і Metasploit з БД перевірено наживо |
| CAN ISO-TP / J1939 у ядрі | `can_proto_register` та ін. захищені в GKI `can.ko` | userspace `python-can-isotp` / `j1939` поверх `can_raw` | ✅ перевірено наживо на `vcan0` |
| BNEP (Bluetooth PAN) | `bt_sock_register` поза KMI | — | 🟡 вантажиться, із залізом не перевіряли |
| USB-net `rndis_host`, `qmi_wwan`, `cdc_mbim`, `dm9601`, `mcs7830` | потрібні захищені символи GKI | працюють `r8152`/`asix`/`ax88179`/`cdc_ether`/`smsc95xx` | 🟡 вантажаться, із залізом не перевіряли |
| RNDIS-гаджет (BadUSB-мережа) | не ввімкнено в стоковому конфігу | ECM-гаджет | 🟡 вбудовано в ядро, не перевіряли |
| BT-адаптер `bpa10x`, NFC PN533 (USB), USB CAN Kvaser/EMS/ESD/UCAN | не ввімкнено в стоковому конфігу | — | 🟡 вантажаться, із залізом не перевіряли |
| NFS клієнт і сервер | не ввімкнено в стоковому конфігу | — | ✅ `nfs`/`nfs4`/`nfsd` у ядрі (у Kali потрібні `nfs-common` / `nfs-kernel-server`) |
| USB Wi-Fi `carl9170` (AR9170), `zd1211rw` (ZD1211), `rndis_wlan` (Broadcom 4320) | потрібні функції USB і `usbnet`, які Google вирізав з ядра та `usbnet.ko` (поза KMI) | інші чипсети з таблиці вище | 🟡 вантажаться самі при старті ядра NetHunter, із залізом не перевіряли |

---

## Встановлення

> ⚠️ Розблокування завантажувача **стирає всі дані**. Зробіть резервну копію. Після розблокування Play Integrity (strong) не проходитиме — частина банківських застосунків і Google Wallet можуть не працювати.

**Потрібно:**

1. **Флешабельний модуль** `nethunter-kmods-metroid-ab<build>.zip` з [Releases](../../releases) — беріть реліз під свою прошивку (`adb shell uname -r`); останній — `ab16146939` (C5.0-261127-1550).
2. **Стоковий `init_boot.img`** саме *вашої* збірки — для root через Magisk і для відкату. Заводські образи Nothing дзеркалить спільнота: [nothing_archive](https://github.com/spike0en/nothing_archive) (беріть збірку, що збігається з `adb shell getprop ro.build.fingerprint`). Цей репозиторій **не** поширює пропрієтарні образи Nothing.
3. [Magisk](https://github.com/topjohnwu/Magisk/releases) (KernelSU у режимі LKM теж підходить).

**1 — Розблокувати завантажувач.** Увімкніть *OEM unlocking* і *USB debugging* у параметрах розробника, потім:

```bash
adb reboot bootloader && fastboot flashing unlock
```

Підтвердіть на пристрої (це стирає дані), пройдіть налаштування, знову увімкніть USB debugging.

**2 — Root через Magisk.** Пропатчте стоковий `init_boot.img` у застосунку Magisk (*Install → Select and Patch a File*), заберіть пропатчений образ і прошийте:

```bash
adb reboot bootloader
fastboot flash init_boot magisk_patched-XXXXX.img
fastboot reboot
```

Відкат, якщо телефон не вантажиться: `fastboot flash init_boot <стоковий init_boot.img>`.

**3 — Прошити модуль.** Залийте zip, далі Magisk → *Modules → Install from storage* → zip → *Reboot*.

Після перезавантаження все вантажиться автоматично: модулі ядра і драйвер інжекції вбудованого Wi-Fi (приблизно через 15 с). Перевірити:

```bash
adb shell su -c "nh-kmod status"          # очікувано: усі модулі [+], autoload: on
adb shell su -c "nh-wlan-driver status"   # очікувано: driver: injection build (monitor + injection), swap on boot: on
```

Запобіжники: перед кожним завантаженням драйверів і кожною підміною Wi-Fi пишеться маркер; якщо телефон перезавантажився посередині, наступний старт це пропускає (`autoload: off` / `swap on boot: off`) і лишає стоковий стан, тож погана збірка не спричинить цикл. Увімкнути знову: `nh-kmod autoload on` / `nh-wlan-driver autoswap on`. Аварійний вихід: безпечний режим Magisk (затиснути «гучність вниз» під час завантаження) або прошити стоковий `init_boot.img`.

**4 — Kali NetHunter.** Встановіть **NetHunter Generic ARM64 (Full)** для Magisk з [kali.org](https://www.kali.org/get-kali/#kali-mobile) (окремого образу під Phone (3) немає, generic правильний), перезавантажте, налаштуйте Kali chroot у застосунку. Фікси NetHunter нижче застосовуються автоматично при встановленні/завантаженні модуля.


**Injection на вбудованому Wi-Fi** входить у цей один модуль і увімкнена за замовчуванням: після старту драйвер Wi-Fi підміняється **у пам'яті** на перезібраний — з виправленнями монітора та інжекцією кадрів; стоковий файл у `vendor_dlkm` не змінюється і повертається після будь-якого перезавантаження без модуля. Підміна прив'язана саме до цієї збірки прошивки (перевіряються ядро, збірка vendor і стоковий драйвер) і пропускається після оновлення Nothing OS, доки драйвер не перезберуть. Вимкнути: `nh-wlan-driver autoswap off`. Результати тестів, обмеження і запобіжники: [wlan-inject/README.uk.md](wlan-inject/README.uk.md).

---

## Варіант B: власне ядро NetHunter (необов'язково)

Власне boot-ядро — **те саме ядро Google GKI**, зібране з того самого коміту ACK (`f0987337fa35`) і зі стоковим конфігом, плюс усе з офіційного списку опцій ядра NetHunter, що можна додати без зміни KMI (модулями, а System V IPC — вбудовано з патчем, що зберігає розкладку `task_struct`; звірку див. у [kernel-recipe](kernel-recipe/README.uk.md#звірка-з-офіційним-списком-nethunter-106-опцій)). `uname -r` стоковий, KMI ідентичний збірці Google (усі 9175 експортів, ті самі CRC), тож вендорні модулі Qualcomm і модулі Google з `system_dlkm` вантажаться як завжди. Перевірено наживо (без прошивки, через `fastboot boot`): Wi-Fi з injection, LTE на обох SIM, усі стокові модулі; ISO-TP і J1939 — функціонально. Як зібрано й перевірено: [kernel-recipe/README.uk.md](kernel-recipe/README.uk.md).

**Під кожну збірку прошивки** — випущено під C5.0-260924-2115 (`ab15756704`) і C5.0-261127-1550 (`ab16146939`); беріть `nethunter-boot.img` із того ж релізу, що й модуль.

| Додає | Стан |
|---|---|
| System V IPC: PostgreSQL → база Metasploit, `ipcmk`/`ipcs` | ✅ перевірено: PostgreSQL 18, `msfconsole` + `db_connect`, ~97 тис. процесів із семафорами без помилок |
| CAN ISO-TP / J1939, tc-фільтр за CAN-id | ✅ перевірено на `vcan0` |
| NFS клієнт і сервер | ✅ у ядрі (монтування — з `nfs-common`/`nfs-kernel-server` у Kali) |
| Діагностика netlink (`ss -A netlink`), `rmmod -f` | ✅ |
| USB CAN-адаптери Kvaser / EMS / ESD / UCAN | 🟡 вантажаться |
| Bluetooth PAN (BNEP), адаптер BPA10x | 🟡 вантажаться |
| USB-net host RNDIS / QMI / MBIM / DM9601 / MCS7830 | 🟡 вантажаться |
| NFC-зчитувачі PN533/PN532 (USB) | 🟡 вантажаться |
| RNDIS-гаджет (BadUSB-мережа) | 🟡 вбудовано |
| USB Wi-Fi AR9170 (`carl9170`), ZD1211 (`zd1211rw`), Broadcom 4320 (`rndis_wlan`) | 🟡 вантажаться |

**Спершу — без прошивки.** Ядро завантажується в пам'ять один раз; будь-яке перезавантаження повертає стокове:

```bash
adb reboot bootloader
fastboot boot nethunter-boot.img
```

```bash
adb shell su -c "nh-gki status"
```

Потрібен свіжий `fastboot` (Android SDK platform-tools); старий 31.x на macOS не бачить телефон у режимі fastboot.

**Постійно** (перевірено: телефон сам стартує на цьому ядрі, і після звичайних перезавантажень теж; але спершу — варіант без прошивки). Прошийте в поточний слот; стоковий `boot.img` вашої прошивки тримайте поруч — ним і повертаєтесь:

```bash
fastboot getvar current-slot
```

```bash
fastboot flash boot_b nethunter-boot.img
```

Повернути стокове: `fastboot flash boot_b boot.img` (слот — ваш поточний). Magisk живе в `init_boot` і лишається. Перед оновленням Nothing OS поверніть стоковий `boot.img`.

**Модуль той самий** (модуль і `nethunter-boot.img` беріть з одного релізу — модуль упізнає ядро за точним `/proc/version`; ядру з System V IPC потрібен модуль v8+): на стоковому ядрі ці функції сплять, на ядрі NetHunter `nh-gki` вантажить їх після старту — разом із власними `can.ko`/`cdc_ncm.ko`/`nfc.ko`/`usbnet.ko` замість гуглівських (у тих вирізано експорти, потрібні J1939, MBIM, PN533 і `rndis_wlan`; якщо наш не завантажиться — повертається гуглівський). Для старих USB Wi-Fi ядро NetHunter ще й лишає кілька експортів, які Google вирізає ([extra-exports.txt](kernel-recipe/extra-exports.txt)): це лише нові експорти, KMI не змінюється. Вимкнути: `nh-gki autoload off`.

Ціна: у цьому ядрі вимкнено `CONFIG_MODULE_SIG_PROTECT` — інакше модулі Google з `system_dlkm`, підписані чужим для цього ядра ключем, втратили б доступ до захищених символів. Тож модулі Google вантажаться як «непідписані» (ядро позначається taint `E`), а GKI-захист символів не застосовується.

System V IPC тримається на невеликому патчі ([kernel-recipe/patches](kernel-recipe/patches/)): поля `sysvsem`/`sysvshm` лежать у запасних слотах `ANDROID_KABI_RESERVE(6..8)` структури `task_struct`, тож її розмір, зміщення полів і CRC експортів ті самі, що в Google (той самий прийом використовує Halium). Ці слоти вільні в цьому коміті ACK, і жоден модуль Qualcomm чи Google не звертається до них через `current` (звернення через інші вказівники статично до кінця не відсіяні); модуль, який писав би туди, ламав би ядро при завершенні процесів — у тесті ~100 тис. процесів пройшли без помилок. Android формально вимагає `SYSVIPC` вимкненим (`android-base.config`), але на завантаження це не впливає.

---

## Команди-утиліти

Усі в `/system/bin` після перезавантаження (до першого — повним шляхом).

| Команда | Що робить |
|---|---|
| `nh-kmod load \| unload \| status \| autoload on\|off` | завантажити/вивантажити драйвери, показати стан |
| `nh-wlan monitor [канал] \| managed \| channel N \| status` | monitor mode вбудованого Wi-Fi (типово канал 6 — **обов'язковий**, без каналу монітор мертвий) |
| `nh-wlan coex \| coex channel N \| coex stop` | монітор `mon0` поруч із підключеним Wi-Fi; `coex channel N` переводить `mon0` на канал N (2,4/5 ГГц, 20 МГц, без DFS), Android Wi-Fi при цьому відключається до `coex stop`. Канал ставиться через WEXT (`iwconfig`): на ядрі 6.6 cfg80211 не дає `iw set channel` для монітора, поки працює інший інтерфейс. Перевірено наживо: 12 переходів з 12 |
| `nh-wlan-driver swap \| restore \| status \| autoswap on\|off` | підмінити драйвер вбудованого Wi-Fi на збірку з injection або повернути стоковий (підміняється автоматично при старті) |
| `nh-gki load \| unload \| status \| autoload on\|off` | функції ядра NetHunter (варіант B): CAN ISO-TP/J1939 і USB CAN-адаптери, BT PAN, USB-net, NFC PN533, NFS, USB Wi-Fi AR9170/ZD1211/Broadcom 4320; на стоковому ядрі нічого не робить |
| `nh-hid on [--app <пакет>] \| off \| status` | USB-клавіатура і миша (`/dev/hidg0`, `/dev/hidg1`) для HID-атак NetHunter і застосунків на зразок USB Keyboard з [android-keyboard-gadget](https://github.com/pelya/android-keyboard-gadget) — ті самі HID-дескриптори; патч ядра того проєкту тут не потрібен (configfs HID є в стоковому ядрі). `--app <пакет>` відкриває ці два вузли одному застосунку (власник — його uid, окремий тип SELinux; після перепідключення кабелю права відновлюються самі); на час увімкнення/вимкнення adb по USB на кілька секунд відпадає |
| `nh-bt start \| stop \| status \| install-bluebinder` | вбудований Bluetooth як `hci0` через AIDL-міст |
| `nh-fix-nethunter boot \| cache \| commands \| su \| check` | фікси NetHunter нижче |

Поки активний монітор Wi-Fi/BT, Android Wi-Fi/Bluetooth вимкнений (HAL обслуговує одного клієнта); утиліти зберігають і відновлюють ваші налаштування. Для LE використовуйте `btmgmt find -l` / `bluetoothctl scan on`, а не `hcitool lescan`. У Kali запускайте `tcpdump -Z root`.

## Фікси NetHunter (автоматичні)

Модуль виправляє три проблеми NetHunter, характерні для цього 64-бітного пристрою з лише AIDL HAL на Android 15+. Оригінали збережено в `/data/adb/nethunter-kmods-fix/`; чіпаються лише стандартні артефакти NetHunter (або наші попередні) — змінене вручну не чіпається.

- **32-бітний busybox** — модуль NetHunter для Magisk постачає 32-бітний `busybox_nh`; цей телефон суто arm64, тож він не запускається, і після перезавантаження NetHunter показує Kali як «Not yet installed». `nh-fix-nethunter` підставляє 64-бітний busybox щозавантаження.
- **`su: unknown user root`** — `post-fs-data.sh` NetHunter створює `su → busybox` до того, як Magisk змонтує свій `su`, а NetHunter Terminal губить `/product/bin` з `PATH`. Модуль перенаправляє `su` на Magisk `su` і не дає посиланню на busybox повернутися. (Баг з `PATH` — у застосунку, його треба повідомити апстріму.)
- **Вбудований Bluetooth** — `bluebinder` з NetHunter вміє лише старий HIDL `@1.0` HAL; у пристрою є лише AIDL `IBluetoothHci`. `nh-btbridge` — власний міст AIDL HAL ↔ `/dev/vhci`; Kali-шний `bluebinder` замінено обгорткою, яка його запускає.
- **Custom Commands монітора wlan0** — стандартні «Start/Stop wlan0 monitor mode» не ставлять канал і не чекають вимкнення Wi-Fi (мертвий монітор на цьому чипі); переписані на `nh-wlan`.

---

## Збірка з джерел

Потрібні Docker (образ x86_64 працює через емуляцію на Apple Silicon) і `adb`. Збірка підтягує точні вихідники/артефакти ядра Google і сама звіряє KMI.

```bash
# 1. стокові вхідні дані (тут не поширюються — беруться з вашого пристрою + Google CI)
adb shell 'zcat /proc/config.gz' > stock/device.config
#    розпакуйте vendor_dlkm.img вашої прошивки у fw/logical/vendor_dlkm (fsck.erofs --extract)

# 2. сторонні драйвери і бібліотеки пристрою для лінкування (у репозиторії не зберігаються)
tools/fetch-oot.sh          # клонує morrownr/8812au, 8814au, aircrack-ng/rtl8188eus (піновані)
tools/fetch-devlibs.sh      # adb pull libbinder_ndk.so тощо для лінкування nh-btbridge

# 3. повна відтворювана збірка + усі перевірки сумісності + готовий zip
tools/build-all.sh 15756704 f0987337fa351d7e303b071df533fd4c1c194687
#                  ^ab-збірка ^коміт kernel/common (з `adb shell uname -r`)
```

Після оновлення Nothing OS повторіть крок 1 з новим `vendor_dlkm`/конфігом і `tools/build-all.sh <новий ab> <новий sha>`.

Драйвер вбудованого Wi-Fi збирається окремо (йому потрібні джерела ядра Nothing, а не Google): [wlan-inject/README.uk.md](wlan-inject/README.uk.md).

### Структура

```
module/nethunter-kmods/   Модуль Magisk/KernelSU: скрипти-утиліти (.ko/прошивки збираються, не комітяться)
wlan-inject/              як зібрати цей драйвер: дельта апстріму, паритет зі стоковою збіркою, патчі injection, перевірки
kernel-recipe/            варіант B: власне ядро NetHunter — збірка з коміту ACK, перевірка KMI проти Google, boot.img, тест на пристрої
btbridge/nh-btbridge.c    Міст AIDL Bluetooth HAL ↔ /dev/vhci  (+ build.sh)
patches/                  5 мінімальних патчів драйверів, по одному файлу, кожен пояснено
config/                   фрагмент конфігу ядра: що додано і що неможливо та чому; nh-kernel-only.list — модулі лише для ядра NetHunter
oot/                      модуль minstrel_ht + наш клей для out-of-tree Realtek-драйверів
tools/                    build-all.sh, fetch-*.sh, check_gki_access.py (симулятор завантаження GKI), check_nh_kernel_access.py (те саме для ядра NetHunter, з CRC), add-gki-extras.sh, kocrc.py, add-wlan-inject.sh
docker/                   образ збірки clang-18 arm64
```

---

## Видалення

Magisk → *Modules* → видалити `nethunter-kmods` (і NetHunter) → Reboot, потім прошити стоковий `init_boot.img`. Заблокувати завантажувач (стирає дані, лише стокова прошивка): `fastboot flashing lock`.

## Ліцензія

- Скрипти, патчі, `nh-btbridge.c` і обгортка minstrel — **GPL-2.0** (похідні від ядра), див. [LICENSE](LICENSE).
- Репозиторій **не** містить: пропрієтарних образів Nothing, бінарників ядра Google, системних бібліотек пристрою, жодних прошивкових блобів. Збірка підтягує їх з першоджерел; `fetch-devlibs.sh` бере бібліотеки для лінкування з вашого ж пристрою.
- Release-zip містить прошивки з [linux-firmware](https://gitlab.com/kernel-firmware/linux-firmware) під їхніми вендорськими ліцензіями (див. `WHENCE` того проєкту; тексти ліцензій — у `firmware/LICENSES/` модуля) і прошивку ZD1211 (GPL-2.0, з пакета Debian [zd1211-firmware](https://deb.debian.org/debian/pool/non-free-firmware/z/zd1211-firmware/), `firmware/zd1211/`).
- `wlan-inject/patches/` змінює джерела Qualcomm qcacld-3.0 / qca-wifi-host-cmn / fw-api і зберігає їхню ліцензію ISC; монітор та injection — робота [Loukious](https://github.com/Loukious/vendor_qcom_opensource_wlan), дельта версій — з CodeLinaro. Походження кожного файла: [wlan-inject/README.uk.md](wlan-inject/README.uk.md).
- Out-of-tree Wi-Fi драйвери — окремі проєкти: [morrownr/8812au-20210820](https://github.com/morrownr/8812au-20210820), [morrownr/8814au](https://github.com/morrownr/8814au), [aircrack-ng/rtl8188eus](https://github.com/aircrack-ng/rtl8188eus).

## Дисклеймер

Надається як є, для дослідження і авторизованого тестування систем і мереж, якими ви володієте або маєте дозвіл тестувати. Розблокування завантажувача і зміна оточення ядра можуть вивести пристрій з ладу, позбавити гарантії і зламати гарантії безпеки; ви робите це на власний ризик. Автори не відповідають за шкоду чи зловживання.
