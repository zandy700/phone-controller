# 手机方向盘 Phone Controller

[English](README.md) | 中文

**把手机当方向盘玩电脑赛车游戏。** 手机左右倾斜就是转向，油门、刹车、氮气按钮在拇指底下。电脑可以是 Mac 或 Windows，手机可以是 iPhone 或安卓。

<p align="center">
  <a href="promo/phone-controller-promo.mp4"><img src="promo/preview.gif" width="270" alt="30 秒演示：倾斜手机转向，按住油门刹车，调方向灵敏度，自定义按键"></a>
  <br>
  <sub><a href="promo/phone-controller-promo.mp4">▶ 看 30 秒演示（有声音）</a></sub>
</p>

## 它是怎么工作的

电脑上运行一个小程序（下面叫“助手”）。手机连上同一个 Wi-Fi，打开助手给的网址，手机的倾斜和按键就会变成电脑上的键盘按键。对游戏来说就跟你在按键盘一样，所以**能用键盘玩的游戏都能用**。

手机上不用装任何东西，用 Safari（iPhone）或 Chrome（安卓）打开一个网页就行。

| 手机 ↓ / 电脑 → | Mac | Windows |
|---|---|---|
| **iPhone** | 浏览器网页，或 iPhone App | 浏览器网页，或 iPhone App |
| **安卓** | Chrome 浏览器网页 | Chrome 浏览器网页 |

## 第一步：下载

| 你的电脑 | 下载 | 怎么打开 |
|---|---|---|
| **Mac** | [PhoneController-Mac.zip](../../releases/latest/download/PhoneController-Mac.zip) | 解压，双击 **start-mac.command** |
| **Windows** | [PhoneController-Windows.zip](../../releases/latest/download/PhoneController-Windows.zip) | 解压，双击 **start-windows.bat** |

也可以在 [Releases 页面](../../releases/latest) 下载。

## 第二步：在电脑上启动助手

### Mac

1. 解压后双击 **start-mac.command**。
2. 如果 macOS 说“无法验证开发者”或“无法检查是否包含恶意软件”：打开 **系统设置 → 隐私与安全性**，往下拉，点 **仍要打开**。只需要做一次。
3. 如果电脑没装过 Python，会弹出安装“命令行开发者工具”的窗口，点 **安装**。装完再双击一次 start-mac.command。
4. **允许按键。** 第一次运行时 macOS 会问是否允许“终端”控制电脑。点允许，或者到 **系统设置 → 隐私与安全性 → 辅助功能**，打开 **终端**。然后关掉终端窗口，再双击 start-mac.command 重新启动。
5. 如果问 Python 是否接受网络连接，点 **允许**。

窗口里会显示一个网址（类似 `https://192.168.1.20:8443/?k=a1b2c3`）和配对码。**这个窗口别关**，关了就断开了。

### Windows

1. **先装 Python（只需一次）。** 到 [python.org/downloads](https://www.python.org/downloads/) 下载，安装时**一定要勾选 “Add python.exe to PATH”**，再点 **Install Now**。需要 Python 3.11 或更新版本。
   也可以在 Microsoft Store 里搜索 Python 3.12 安装。
2. 解压后双击 **start-windows.bat**。
3. 如果出现蓝色的“Windows 已保护你的电脑”：点 **更多信息 → 仍要运行**。
4. 第一次运行会自动安装一个小组件（cryptography），用来生成安全证书。如果下载失败（国内网络有时连不上），打开命令提示符运行下面这行，再双击 start-windows.bat：
   ```
   python -m pip install --user cryptography -i https://pypi.tuna.tsinghua.edu.cn/simple
   ```
5. **防火墙**弹窗问到 Python 时，勾选 **专用网络**，点 **允许访问**。如果你的 Wi-Fi 在 Windows 里是“公用网络”，要么把公用也勾上，要么把网络改成专用：**设置 → 网络和 Internet → WLAN → 你的网络 → 专用网络**。

窗口里会显示网址和配对码。**这个窗口别关。**

## 第三步：手机连上

手机和电脑要连**同一个 Wi-Fi**。

### iPhone（浏览器版，不用装 App）

第一次要装一个证书，大约 2 分钟，以后就不用了。原因是 iPhone 只给“安全”网页提供倾斜数据。

1. 在 iPhone 的 Safari 里打开助手显示的证书地址：`http://电脑的地址:8443/ca`（窗口里有完整链接）。点 **允许** 下载。
2. 打开 **设置**，最上面会出现 **已下载描述文件**，点进去 → **安装**。
3. 再到 **设置 → 通用 → 关于本机 → 证书信任设置**，打开 **Phone Controller** 的开关。
4. 回到 Safari，打开助手显示的网址（`https://…:8443/?k=…`）。
5. 点 **Start driving**，然后点 **允许** 访问运动与方向。

小提示：在 Safari 里点 **分享 → 添加到主屏幕**，桌面上就有一个“Controller”图标，点开是全屏的。

这个证书只对家里局域网的地址有效，不能冒充真正的网站。不想要了可以在 **设置 → 通用 → VPN 与设备管理** 里删掉。

### 安卓（Chrome）

1. 在 Chrome 里打开助手显示的网址（`https://…:8443/?k=…`）。
2. Chrome 会提示“您的连接不是私密连接”，因为证书是你自己电脑生成的。点 **高级 → 继续前往…（不安全）**。不用装证书。
3. 点 **Start driving**。会自动全屏并横屏。退出全屏后点顶部的 ⛶ 回来。
4. 可选：Chrome 菜单 ⋮ → **添加到主屏幕**。

安卓上按按钮会有轻微震动，可以在 ⚙ → More 里关掉。

### iPhone App（可选）

`ios/` 文件夹里有一个 iPhone App，功能和网页版一样，但**不用装证书**，打开后选电脑、输入配对码就能连。需要一台 Mac 和 Xcode 自己装到手机上：

1. 打开 Xcode。如果提示安装组件，点 **Install**。
2. **Xcode → Settings → Accounts**，点 **+** 用 Apple ID 登录，免费账号就行。
3. 打开 `ios/PhoneController.xcodeproj`。左边点 **PhoneController**，再点 **Signing & Capabilities**，把 **Team** 设成你自己（Personal Team）。
4. 用数据线连上 iPhone，在手机上点 **信任**。到 iPhone **设置 → 隐私与安全性 → 开发者模式** 打开，手机会重启。
5. 在 Xcode 顶部选你的 iPhone，点 **▶ 运行**。
6. 第一次打开会提示“未受信任的开发者”。到 **设置 → 通用 → VPN 与设备管理**，点你的 Apple ID → **信任**。

用免费 Apple ID 装的 App 7 天后会打不开，连上 Mac 再点一次 ▶ 就好。

App 会自动在列表里找到电脑（Mac 和 Windows 都可以）。找不到的话，直接输入助手窗口显示的地址。

## 第四步：开玩

1. 在电脑上**点一下游戏窗口**，让游戏处于前台。
2. 手机横过来像方向盘一样握着。点 Start 那一刻的角度就是“正前方”，随时点 **Center** 重新回正。
3. 下面两个大按钮是油门和刹车，可以同时转向、踩油门、按氮气。

默认按键：W/A/S/D 方向，空格手刹，Shift 氮气，C 视角，R 重置，Esc 暂停。

### 调方向手感

点顶部的方向条（或 ⚙）。左边有个方向盘会跟着手机转，可以边看边调。这个界面打开时游戏不会收到转向。

- **Relaxed / Balanced / Twitchy**：放松 / 平衡 / 灵敏，三个预设。
- **Sensitivity（灵敏度）**：倾斜多少度打满方向。越高越灵敏。
- **Response near center**：Gentle 小角度几乎不转，适合走直线；Even 线性；Quick 稍微一歪就转很多。
- **Ignore small wobbles**：中间多大的抖动忽略不计。
- **Smoothing**：手抖时更稳，但会有一点延迟。
- **Smooth / Simple**：游戏只认“按下/松开”。Smooth 倾斜越多按得越快，转向更细腻；如果车左右晃，换成 Simple。
- **Reverse direction**：左右反了就打开。

### 改按键和布局

点 ✎ 进入编辑：

- 拖动按钮可以移动，拖右下角可以改大小。
- 点按钮可以改名字、按键、颜色、形状。
- **+** 添加按钮。
- 组合键（比如 Ctrl+Shift）：点按钮 → 改按键 → 切到 **Combo** → 依次点要的键（最多 4 个）→ **Done**。

设置和布局都存在手机上。注意：主屏幕图标和 Safari 里是两份独立的设置，建议在主屏幕图标里调。

## 常见问题

**手机打不开网址？**
- 确认手机和电脑在同一个 Wi-Fi（手机别开流量、别开 VPN）。
- 电脑上的助手窗口有没有开着。
- Windows：防火墙有没有允许 Python（见上面第 5 步）。
- 有些公共 Wi-Fi、公司和学校网络会禁止设备之间互相连接，换家里的 Wi-Fi 或用手机热点。

**显示 “Wrong code”？** 网址里 `?k=` 后面的配对码不对。重新打开助手窗口里显示的完整网址。

**换了 Wi-Fi 打不开？** 电脑的地址变了，打开助手新显示的网址就行。配对码不变。

**连上了但游戏没反应？**
- 先点一下游戏窗口，让它在前台。
- Mac：检查 **辅助功能** 里有没有打开终端，打开后要重启助手。
- Windows：如果游戏是“以管理员身份运行”的，右键 start-windows.bat → **以管理员身份运行**。
- 少数游戏用很底层的方式读键盘，会忽略软件模拟的按键。其他游戏能用、只有这个不行，多半是这个原因。

**手机锁屏或断网会怎样？** 大约半秒内所有按键都会松开，车不会自己开走。

**Windows 上的键名？** Option 对应 **Alt**，Cmd 对应 **Windows 键**，手机上会自动显示成 Alt 和 Win。

**提示端口被占用？** 已经有一个助手在运行了，关掉另一个窗口。

**只想测试连接？** 在终端运行 `python3 server.py --dry-run`（Windows 用 `python server.py --dry-run`），按键只会显示在窗口里，不会真的按下去。

## 安全

- 网址里的 `?k=…` 配对码相当于密码，同一个 Wi-Fi 的其他人没有它就控制不了你的电脑。
- 所有数据只在你家局域网里传，不经过任何服务器。
- 不支持 Linux 电脑。
