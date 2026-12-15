# Windows 代码签名指南（PaperDrill）

> 结论先说：
> * **对外分发**：需要 CA 签发的代码签名证书（OV/EV），私钥在硬件令牌/云 HSM，
>   用 `signtool` 签名并加 RFC3161 时间戳；能去掉“未知发布者”，并逐步积累
>   SmartScreen 信誉。
> * **本机自用**：签名不是本机“打不开”的解药。后续定位发现，拦截的关键是
>   **执行文件所在目录**——桌面/用户目录里的程序，普通权限下被禁止写
>   `%TEMP%` / `%APPDATA%`，而标准安装位置（System32 / Program Files /
>   `%LOCALAPPDATA%`）里的程序正常。把 PaperDrill 安装到
>   `%LOCALAPPDATA%\Programs\PaperDrill\` 即可，**无需签名**
>   （见 [docs/17](17-启动被安全软件拦截的排查与规避.md)）。
>   自签名证书实测无效；CA 证书只对对外分发有意义。

## 1. 代码签名是什么

Windows Authenticode 用证书私钥对 PE 文件（exe/dll）的哈希做签名，并把证书链
与**时间戳**一起写进文件。目标机验证链：

```
exe 的签名 → 证书链 → 受信任的根证书颁发机构 → 时间戳
```

能解决的：

* 文件属性「数字签名」页显示签名者；
* Windows/SmartScreen 的「未知发布者」提示消失（信誉需要时间积累）；
* 企业软件分发策略、部分白名单认“有签名的发布者”。

**不能保证**：杀毒软件（火绒等）的 HIPS / 行为防护 / 白名单一定放行——本机就是反例。

## 2. 方案 A：CA 证书（公开分发唯一正确做法）

### 2.1 证书与限制

* 类型：**OV**（组织验证）或 **EV**（扩展验证）。EV 对 SmartScreen 信誉更友好；
* **2023-06 起** CA/Browser Forum 要求代码签名私钥存放在**硬件令牌（USB Token）
  或云 HSM**，CA 不再签发可导出的 `.pfx`；
* 需要营业执照/组织信息、电话或邮件核验；个人可申请部分 CA 的 OV（需身份证明）；
* 参考费用（以 CA 报价为准）：OV 约 ￥1500–3000/年，EV 约 ￥3000–6000/年；
  签发周期约 1–7 个工作日 + 令牌邮寄；
* 可选云签名服务（无需 USB 令牌）：Azure Trusted Signing、SSL.com eSigner 等，
  但通常有地区/资质门槛。

### 2.2 安装签名工具

`signtool.exe` 不来 Windows 自带，任选其一：

1. 安装 **Windows SDK**（Visual Studio Installer → 单个组件 → Windows SDK，
   或微软官网下载），勾选 “Windows SDK Signing Tools for Desktop Apps”；
2. 或从 NuGet 包 `Microsoft.Windows.SDK.BuildTools` 中取
   `bin\<版本>\x64\signtool.exe`；
3. 或使用 `osslsigncode`（跨平台）。

### 2.3 查找证书指纹

```powershell
Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert |
    Format-List Subject, Thumbprint, NotAfter
```

### 2.4 签名 + 时间戳 + 验证

```bat
:: 用证书存储里的证书（硬件令牌/云 HSM 驱动装好后可见）
signtool sign /sha1 <THUMBPRINT> /fd SHA256 ^
    /tr http://timestamp.digicert.com /td SHA256 /a dist\PaperDrill.exe

:: 或旧式/内部 pfx（现 CA 一般不再提供）
signtool sign /f cert.pfx /p <密码> /fd SHA256 ^
    /tr http://timestamp.digicert.com /td SHA256 dist\PaperDrill.exe

signtool verify /pa /v dist\PaperDrill.exe
```

PowerShell 验证：

```powershell
Get-AuthenticodeSignature .\dist\PaperDrill.exe |
    Format-List Status, StatusMessage, SignerCertificate, TimeStamperCertificate
```

**时间戳必须加**：证书通常 1 年有效；带 RFC3161 时间戳的签名在证书过期后仍然有效
（证明签名发生在证书有效期内）。

### 2.5 本项目封装脚本

```powershell
# 自动查找 signtool（PATH 或 Windows Kits）；找不到时退回 Set-AuthenticodeSignature
powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 `
    -File dist\PaperDrill.exe -CertThumbprint <THUMBPRINT>

# 或 pfx
powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 `
    -File dist\PaperDrill.exe -PfxPath build\signing\PaperDrill.pfx -PfxPassword ***
```

注意：退回 `Set-AuthenticodeSignature` 时**没有 RFC3161 时间戳**（只有旧式
Authenticode 时间戳，且可能失败）；正式发布请用 `signtool`。

## 3. 方案 B：自签名证书（仅本机 / 内网测试）

```powershell
# 1) 生成 Code Signing 证书，导出 .cer/.pfx，可选装到当前用户“受信任的发布者”
powershell -ExecutionPolicy Bypass -File tools\make_selfsigned_cert.ps1 `
    -OutDir build\signing -PfxPassword *** -InstallCurrentUser

# 2) 让本机信任它的根（仅测试机！需要管理员）
certutil -addstore -f Root build\signing\PaperDrillLocalTest.cer

# 3) 签名
powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 `
    -File dist\PaperDrill.exe -CertThumbprint <THUMBPRINT>

# 4) 验证（应为 Valid）
Get-AuthenticodeSignature .\dist\PaperDrill.exe | Format-List Status, SignerCertificate

# 5) 用完后移除根证书（测试机）
certutil -delstore Root <THUMBPRINT>
```

限制：

* 其他机器/其他用户**不认**你的自签名证书，仍然显示“未知发布者/不受信任”；
  必须把同一个根证书装进对方的「受信任的根证书颁发机构」+「受信任的发布者」；
* **不能用于公开分发**；
* 安装根证书是信任锚变更，测试完请删除，不要在生产机长期保留。

## 4. 本机实测：先别急着买证书——拦截的关键是“程序位置”，不是签名

2026-10-20 在本机先做了自签名对照实验：

1. 生成自签名 Code Signing 证书（`CN=PaperDrill Local Test`）；
2. 签名一份 `PaperDrill.exe` 副本；
3. 把根证书装进本机 `LocalMachine\Root` 与 `LocalMachine\TrustedPublisher`；
4. `Get-AuthenticodeSignature` → **Valid**，签名者显示 `CN=PaperDrill Local Test`；
5. 用**普通用户令牌**（计划任务 `/RL LIMITED /IT` 模拟双击）启动这个**已签名** exe：

结果：仍然弹出 `Error: Could not create temporary directory!`，与未签名时相同。

继续做位置对照后，真正原因清楚了（详见 [docs/17](17-启动被安全软件拦截的排查与规避.md)）：

| 试验（均为普通用户令牌） | 结果 |
|---|---|
| **未签名**的 `PaperDrill.exe` 放在**桌面工作区** | 被拒 |
| **同一份未签名 exe** 放在 `%LOCALAPPDATA%\Programs\` | **正常运行** |
| **微软签名**的 `cmd.exe` 复制到桌面 | 被拒（建 `%TEMP%` 目录失败） |
| `cmd.exe` 在 `C:\Windows\System32` | 允许写 `%TEMP%` |
| **CA 签名**的 `git.exe`（`C:\Program Files\Git`） | 允许写 `%TEMP%` |
| 基础版/venv `python.exe`（两份都有 PSF 签名） | 前者在 LocalAppData 允许，后者在桌面被拒 |

结论修正：

* 本机策略信任的是**标准安装位置**（System32 / Program Files / `%LOCALAPPDATA%`），
  不信任桌面/用户目录里的程序——**与是否签名无关**；
* 把程序安装到 `%LOCALAPPDATA%\Programs\PaperDrill\` 后，**不签名也能正常启动**；
* **自签名证书解决不了**这个位置限制（实测）；
* **CA 证书**（OV/EV）仍然是“对外分发、消除未知发布者、积累 SmartScreen 信誉”的正确做法，
  但对本机“打不开”不是必需品。是否买证书取决于你要不要把程序发给别人。

实验用的证书、签名副本与信任项已全部清理；最终采用“安装到 LocalAppData + 桌面快捷方式”方案。


## 5. 与打包流程配合

1. `build_exe.ps1` 产出 `dist\PaperDrill.exe`；
2. 运行 `tools\sign_exe.ps1` 签名；
3. 重新跑一次产物冒烟自检（签名会改变文件哈希，但不影响程序逻辑）：
   ```powershell
   dist\PaperDrill.exe --qt-selftest --bank fixtures\样例题库.xlsx --out <临时目录> --result <临时目录>\result.json
   ```
4. 发布时同时给出 SHA256，便于用户核对：
   ```powershell
   Get-FileHash dist\PaperDrill.exe -Algorithm SHA256
   ```

**注意**：签名会改变 exe 的哈希；如果安全软件按哈希加入过白名单/信任，签名后需要重新加。

## 6. 杀毒软件误报 / 拦截处理

* **火绒**：主界面 → 信任区（添加文件或目录）；或在拦截提示/日志中允许；
  也可通过火绒的样本上报渠道提交误报（附 exe、SHA256、用途说明）；
* **Microsoft Defender**：<https://www.microsoft.com/en-us/wdsi/filesubmission>
  提交误报；SmartScreen 信誉会随签名、下载量、发布时间积累；
* **EV 证书**对 SmartScreen 信誉积累更快，但也不是“立刻全绿”。

## 7. 检查清单

- [ ] 证书带 Code Signing EKU（`New-SelfSignedCertificate -Type CodeSigningCert` 或 CA 证书）
- [ ] 使用 SHA256 摘要
- [ ] 加 RFC3161 时间戳（`/tr ... /td SHA256`）
- [ ] `signtool verify /pa /v` 通过
- [ ] 目标机杀毒软件放行（必要时加信任 / 上报误报）
- [ ] 发布页给出 SHA256
- [ ] 自签名测试结束后移除测试根证书
