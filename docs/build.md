# Nexys4 DDR 版的构建与仿真

## Vivado 构建和烧录

在仓库根目录打开可调用 Vivado 的终端，然后运行以下命令。Windows 下也可在 Vivado 的 Tcl Console 里切到仓库目录并执行 `source scripts/build.tcl`。

```text
vivado -mode batch -source scripts/build.tcl
```

工程适用 Nexys4 DDR 的 Artix-7 XC7A100T，顶层为 `starbreak_top`。脚本会生成时序、资源和 DRC 报告，时序通过后会把烧录文件保存为 `build/starbreak.bit`。引脚来自 [Digilent 的 Nexys4 DDR 约束文件](https://github.com/Digilent/digilent-xdc/blob/master/Nexys-4-DDR-Master.xdc)。

用 USB 编程口连接开发板，在 Vivado Hardware Manager 中找到 FPGA，选择 `build/starbreak.bit` 并执行 Program Device。接上 VGA 显示器后，屏幕应显示标题界面。用中心键开始或冲刺，CPU RESET 键返回标题。板载 LED 0～2 显示剩余生命，LED 3 显示行缓冲告警。

- SW1 关时用四个方向键移动。打开 SW1 后，保持自然握持姿势，LED 4 亮起就可以用倾斜移动。开始下一局时，中心键会在倒计时期间重新校准。校准期间或传感器掉线时可用方向键。
- 体感模式下，快速左右交替摇两次可触发冲刺。开关、轴向和手势参数见[体感与摇杆设计](controls.md)。
- 接到 J8 的耳机或有源音箱可以播放单声道配乐和音效。SW2 打开时静音。

目前完成了 RTL 仿真。首次上板应确认 VGA 能锁定，检查实际握持时的轴向和轻倾、重倾速度，并试玩普通躲弹与双摇。用 J8 检查第 8 秒进入的贝斯和鼓点、第 20 秒的预警音和静音开关。在一局内观察 LED 3 是否亮起。

## Icarus Verilog 仿真

在仓库根目录运行以下 PowerShell 命令。仿真不需要 Vivado 或开发板。

```powershell
New-Item -ItemType Directory -Force build | Out-Null
$rtl = Get-ChildItem rtl/*.sv | ForEach-Object FullName

foreach ($suite in 'game', 'video', 'peripherals', 'elite_video') {
    iverilog -g2012 -s "${suite}_tb" -o "build/$suite.vvp" $rtl "sim/${suite}_tb.sv"
    if ($LASTEXITCODE -ne 0) { throw "$suite compile failed" }
    vvp "build/$suite.vvp"
    if ($LASTEXITCODE -ne 0) { throw "$suite simulation failed" }
}
```

游戏仿真覆盖开局、倒计时、首敌计分、移动、冲刺、30 秒完成、重新开局和精英机提前结算。视频仿真检查一帧的行场同步、有效区、消隐、行缓冲和中心键开局，并把标题画面输出为 `build/title.ppm`。外设仿真覆盖传感器初始化、校准、双摇、读数中断、PCM 播放节拍、音效优先级和静音。精英入场画面输出为 `build/elite.ppm`。

## 更新配乐和音效

用装有 NumPy 的 Python 运行 `python scripts/render_audio.py`，就会更新 FPGA ROM 和 HTML 内嵌音频，并生成 `build/星轨突围-新配乐.wav`。试玩时网页从开局播放整段配乐，暂停后从当前游戏时间恢复。

## 更新波次或精灵

修改 `assets/waves.csv` 或 `assets/sprites.png` 后，用装有 Pillow 的 Python 运行 `python scripts/export_roms.py`。生成的 `.mem` 文件可直接用于仿真和综合。

游戏逻辑在垂直消隐期间按顺序更新实体和处理碰撞。状态在有效扫描期间保持固定，双行缓冲随后逐行合成画面。首版按键移动约为每帧 2.5 个逻辑像素，精英机有独立精灵。游戏逻辑会发出冲刺、受击、击破和精英入场脉冲，音频自行播放对应音效。
