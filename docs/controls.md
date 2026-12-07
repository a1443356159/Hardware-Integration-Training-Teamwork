# 体感与摇杆输入设计

当前 RTL 支持板载按键和 ADXL362。SW1 控制体感，SW2 控制静音。开启体感或开始一局时会采集 32 个样本作为中位，LED 4 亮起表示校准完成。默认将 X 轴反向、Y 轴保持原向，首次上板可以根据实际握持姿势调整 `tilt_input.sv` 的 `SWAP_AXES`、`INVERT_X` 和 `INVERT_Y`。

倾斜映射采用约 35 mg 死区。双摇用 X 轴的高通残差识别，在约 450 ms 内检测四个交替越过 ±180 mg 的峰。阈值已用模拟输入验证，普通躲弹时的误触情况需上板测。

| 输入 | 操作建议 | 接入方式 |
| --- | --- | --- |
| 板载按键 | 左右与前后移动，中键开始或冲刺 | 用于第一轮验证和故障回退 |
| 板载 ADXL362 | 倾斜控制两个轴，快速左右双摇冲刺 | 直接 SPI 读板载传感器，32 个静止样点定中位 |
| 有线 Pmod JSTK/JSTK2 | 摇杆移动，按压或扳机冲刺 | 模块确定为 SPI 型后，经 3.3 V Pmod 接入 FPGA。JSTK2 的 5 字节标准包给出两轴和按键，需依原厂时序留字节间隔 |
| 模拟 `VRx / VRy / SW` 摇杆 | 两轴移动，按压冲刺 | X/Y 进入 ADC，按压进入数字 GPIO。先核对最大电压、供电、GND 和引脚，选按量程调理的 JXADC 或外置 ADC |
| PC 上的 Xbox 手柄 | 左摇杆移动，A/Start 开始，X 冲刺 | Windows XInput 经 USB-UART 转发轴值，FPGA 负责游戏和显示 |

Windows 此前列出了 Xbox Wireless Controller 蓝牙设备和 FPGA 的 COM3，现场探测时未读到实时 XInput 槽位。这只能确认电脑中的设备记录。无源或 SPI 摇杆不会通过 Windows 设备列表报告型号，板旁实物要通过丝印和引脚进一步确认。

Nexys4 DDR 的 USB HOST 官方路径由 PIC24 把 USB HID 键盘或鼠标转换为 PS/2。Xbox 游戏手柄接入设计采用 Windows 桥接。有线 SPI Pmod 适合现场完全脱离上位机的玩法。 [Nexys4 DDR 参考手册](https://digilent.com/reference/_media/reference/programmable-logic/nexys-4-ddr/nexys4ddr_rm.pdf) · [Pmod JSTK2 手册](https://digilent.com/reference/_media/reference/pmod/pmodjstk2/pmodjstk2_rm.pdf) · [XInput 状态接口](https://learn.microsoft.com/en-us/windows/win32/api/xinput/nf-xinput-xinputgetstate)

## 共用输入接口

- `axis_x / axis_y` 为 -127～+127 的整数，正方向向右与向下。摇杆的中位、满量程和死区独立标定，快速接入时先用线性比例。体感沿用一阶低通和约 35 mg 初设死区。
- `start_event / dash_event` 为边沿事件，由硬件锁存到下一个游戏节拍。摇杆松开或断连后发布中立值。不同输入模式通过拨码互斥切换。
- 外接摇杆方案预留 SW0。当前 SW1 关时用板载按键。摇杆模式的 `XInput` 与 Pmod 两路由构建选项选择，最终可按实物改成另一只拨码选择。
- USB-UART 桥接预算为 115200 8N1、六字节消息。草案 `A7 SEQ AX AY FLAGS XOR`，FLAGS bit 0 开始、bit 1 冲刺，XOR 为前五字节异或。线上发送约 0.52 ms，连续 100 ms 无有效消息就回中。
- 首轮验证依次看两轴中位、满量程、方向、按住与快速连击、松手归零，再进入关卡。摇杆按压区别于轴移动的同时发生情况也纳入回放。
