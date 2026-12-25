# PigeonAgents-zh汉化补丁
Pigeon Agents（都几把鸽们）简体中文汉化补丁：直接改写 pigeon.exe 字符参考https://github.com/aokamudedao/PigeonAgents-zh进行的更改
# Pigeon Agents 汉化补丁：Windows 一键脚本失效的根因与修复

> 面向 [aokamudedao/PigeonAgents-zh](https://github.com/aokamudedao/PigeonAgents-zh/tree/main) 的 `应用补丁.bat` / `还原.bat` 修复记录，可作为 Issue、PR 说明或项目文档发布。
>
> 结论先行：原脚本的致命问题不是路径写错，而是 **批处理文件使用了 LF-only（Unix）换行符**，导致 `cmd.exe` 把 `cd /d`、`set /p` 拆错；叠加「必须手动输入 `game` 目录」的交互设计，玩家按常规方式把补丁文件夹放进游戏目录后直接双击必然失败。修复方案为 **CRLF + 纯 ASCII 脚本 + 自动定位 `pigeon.exe` + 拖放支持 + 依赖自检**，`patch.py` 与译文表等核心文件均无需改动。

---

## 1. 背景与复现

上游补丁是一个文件级汉化：直接改写 `game/pigeon.exe` 内嵌的 UTF-8 字符串池（`.rdata`），首次运行会备份 `pigeon.exe.orig_zh_bak`，不涉及 OCR 或资源替换。补丁包内 `应用补丁.bat` / `还原.bat` 负责封装 `patch.py` 调用。

按玩家最自然的使用方式放置文件：

```text
G:\SteamLibrary\steamapps\common\Pigeon Agents\game\
├── pigeon.exe
└── PigeonAgents-zh-1.0.0\        ← 解压后的补丁文件夹直接放进 game
    ├── 应用补丁.bat
    ├── 还原.bat
    ├── patch.py
    ├── refs_idx.json
    └── tr\*.tsv
```

双击 `应用补丁.bat` 后，控制台输出：

```text
'/d' 不是内部或外部命令，也不是可运行的程序或批处理文件。
't' 不是内部或外部命令，也不是可运行的程序或批处理文件。
需要 --game-dir 或 --exe
请按任意键继续. . .
```

在干净的 `cmd.exe` 环境中复现，还会额外看到 `python: can't open file '...\patch.py'`——因为 `cd /d "%~dp0"` 同样没有正确执行，工作目录仍停留在调用者所在目录。

---

## 2. 根因分析

### 2.1 直接原因：LF-only 换行符

上游两个 bat 文件的原始字节为（以 `应用补丁.bat` 为例，共 186 字节）：

```text
@echo off\nchcp 65001 >nul\ncd /d "%~dp0"\nif "%~1"=="" (\n  set /p GD=请输入游戏 game 目录路径（含 pigeon.exe）:\n) else (\n  set GD=%~1\n)\npython patch.py --game-dir "%GD%"\npause\n
```

全部行尾只有 `0x0A`（LF），没有 `0x0D 0x0A`（CRLF）。`cmd.exe` 的批处理器假定 Windows 文本行以 CRLF 结束，面对纯 LF 文件时按自身规则切分 token，导致：

| 原语句 | `cmd.exe` 实际表现 | 对应报错 |
|---|---|---|
| `cd /d "%~dp0"` | `cd` 与 `/d` 被拆开，`/d` 被当作独立命令执行 | `'/d' 不是内部或外部命令…` |
| `set /p GD=请输入…` | 首部被错误切分，残留 `t` 被当作命令 | `'t' 不是内部或外部命令…` |
| `cd` 失败 | 工作目录未切到补丁目录 | `python` 找不到 `patch.py` |
| `GD` 未被赋值 | 最终执行 `python patch.py --game-dir ""` | `需要 --game-dir 或 --exe` |

> 这是典型的「脚本在作者机器上可能没暴露、在玩家环境里必炸」的问题：许多编辑器（VS Code、Git、部分脚本生成流程）默认写 LF，而 Windows 批处理必须用 CRLF。

### 2.2 交互设计放大了问题

即便修正换行符，原脚本仍然要求玩家**手动输入含 `pigeon.exe` 的 `game` 目录完整路径**，并且把中文提示直接写在 UTF-8 编码的 bat 中依赖 `chcp 65001`：

1. 玩家把补丁文件夹放进 `game` 后，`pigeon.exe` 就在上一级目录，脚本却不会去找它；
2. 目录含空格（如 `C:\Program Files (x86)\Steam\...`）时，手输容易漏引号；
3. bat 内含非 ASCII 字面量，实际显示效果取决于系统区域设置与 `chcp` 是否生效，存在编码耦合风险；
4. 缺少 Python / `capstone` 依赖检查：短标签重定位需要 `capstone`，缺失时 `patch.py` 会在 `try_relocate()` 中直接抛 `ModuleNotFoundError`；
5. `还原.bat` 未预先校验 `pigeon.exe.orig_zh_bak` 是否存在，失败信息不够直观。

---

## 3. 修复方案

### 3.1 编码与换行规范化

- 两个 bat 统一改为 **CRLF 换行 + 纯 ASCII 内容**（143 / 140 行，0 个裸 LF，0 个非 ASCII 字节）。
- 保留 `chcp 65001 >nul 2>&1` 并显式设置 `PYTHONIOENCODING=utf-8`、`PYTHONUTF8=1`：脚本自身不受代码页影响，同时 Python 输出的中文提示仍可正常显示。
- `setlocal EnableExtensions DisableDelayedExpansion` 限定环境变量作用域，避免污染调用者终端。

### 3.2 自动定位 `pigeon.exe`

按优先级查找，覆盖绝大多数玩家的解压位置：

| 优先级 | 检查路径 | 对应放置方式 |
|---|---|---|
| 1 | `%HERE%pigeon.exe` | 补丁文件直接解压进 `game` 根目录 |
| 2 | `%HERE%..\pigeon.exe` | **补丁文件夹放进 `game`（本次问题的实际场景）** |
| 3 | `%HERE%..\game\pigeon.exe` | 补丁文件夹放进游戏根目录 |
| 4 | `%HERE%..\..\game\pigeon.exe` | 补丁文件夹放进 `steamapps\common\Pigeon Agents` |
| 5 | 常见 Steam 库路径 | 解压在任意位置，但本机已有 Steam 版游戏 |
| 6 | 交互输入 / 拖放 | 以上均未命中时由用户指定 |
| 7 | 参数 `%1` | 直接把 `game` 文件夹或 `pigeon.exe` 拖到 bat 图标上 |

找到目录后用 `for %%I in ("...") do set "GAME_DIR=%%~fI"` 规范化 `..` 与尾部反斜杠，再以绝对路径调用 `"%HERE%patch.py"`，彻底摆脱当前工作目录依赖。

### 3.3 两个容易被忽略的 `cmd` 坑

**坑一：括号块内的 `%VAR%` 在进入块时即展开。**

```bat
if not defined GAME_DIR if not defined EXE_PATH (
  set "USER_PATH="
  set /p "USER_PATH=> "
  call :resolve_arg "%USER_PATH%"   :: 错误：此处 %USER_PATH% 恒为空
)
```

必须把 `call :resolve_arg` 移到右括号之后，才能读到 `set /p` 刚写入的值。

**坑二：拖放/粘贴路径自带引号，且 `%VAR:"=%` 在此处行为不可靠。**

用户输入常为 `"C:\...\Pigeon Agents\game"`，直接拼成 `"%USER_PATH%"` 会变成双引号嵌套，含空格路径被截断。而实测 `set "USER_PATH=%USER_PATH:"=%"` 在本上下文会被展开为 `set "USER_PATH="="`，同样出错。最终采用更安全的方式剥离外层引号：

```bat
for /f "delims=" %%A in ("%USER_PATH%") do set "USER_PATH=%%~A"
if defined USER_PATH call :resolve_arg "%USER_PATH%"
```

`%~A` 由 `for` 变量修饰符负责去引号，不依赖字符串替换语法。

### 3.4 依赖与错误防护

- 依次探测 `py -3`、`python`、`python3`，找不到时给出安装指引并退出。
- `应用补丁.bat` 检测 `capstone`，缺失时尝试 `python -m pip install capstone`，仍失败则降级警告而非静默崩溃。
- `还原.bat` 调用前检查 `pigeon.exe.orig_zh_bak`，缺失时明确提示先执行安装，避免误操作。
- 所有异常路径统一 `goto :fail`，返回非零退出码并保留 `pause`，便于双击运行时阅读日志。

---

## 4. 修改前后对比

| 维度 | 上游原版 | 修复版 |
|---|---|---|
| 换行符 | LF-only（致命） | CRLF |
| 脚本字符集 | UTF-8 含中文提示 | 纯 ASCII，编码无关 |
| 定位游戏目录 | 仅手输完整路径 | 5 级自动探测 + 拖放 + 手输 |
| 放置方式 `game\PigeonAgents-zh-1.0.0` | 报错 | 双击即用 |
| 路径含空格 / 带引号 | 需自行处理 | 自动规范化 |
| Python / capstone | 无检查 | 自动探测与安装 |
| 还原前备份校验 | 无 | 有 |
| 退出码 | 恒为 0（`pause` 吞掉） | 成功 0 / 失败 1 |
| `patch.py` / `tr/*.tsv` / `refs_idx.json` | — | **完全不变** |

---

## 5. 完整脚本

<details>
<summary>应用补丁.bat（CRLF / ASCII）</summary>

```bat
@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul 2>&1
set "PYTHONIOENCODING=utf-8"
set "PYTHONUTF8=1"
cd /d "%~dp0"
set "HERE=%~dp0"
set "GAME_DIR="
set "EXE_PATH="
set "PY="

echo.
echo ==================================================
echo   Pigeon Agents Chinese Patch - APPLY
echo ==================================================
echo.

py -3 -c "import sys" >nul 2>&1
if not errorlevel 1 set "PY=py -3"
if not defined PY (
  python -c "import sys" >nul 2>&1
  if not errorlevel 1 set "PY=python"
)
if not defined PY (
  python3 -c "import sys" >nul 2>&1
  if not errorlevel 1 set "PY=python3"
)
if not defined PY (
  echo [ERROR] Python 3 was not found.
  echo         Install Python 3 from https://www.python.org and enable "Add Python to PATH".
  goto :fail
)
echo [OK] Python: %PY%

%PY% -c "import capstone" >nul 2>&1
if errorlevel 1 (
  echo [INFO] Installing required module "capstone" ...
  %PY% -m pip install capstone --disable-pip-version-check >nul 2>&1
  %PY% -c "import capstone" >nul 2>&1
  if errorlevel 1 echo [WARN] capstone unavailable; short-label relocation may fail.
)

if not "%~1"=="" (
  call :resolve_arg "%~1"
) else (
  echo [INFO] Auto-detecting game directory ...
  call :autodetect
)

if not defined GAME_DIR if not defined EXE_PATH (
  echo.
  echo [INPUT] pigeon.exe was not found automatically.
  echo         Drag and drop the game folder ^("game"^) or pigeon.exe into this
  echo         window, or type the full path, then press Enter:
  set "USER_PATH="
  set /p "USER_PATH=> "
)
for /f "delims=" %%A in ("%USER_PATH%") do set "USER_PATH=%%~A"
if defined USER_PATH call :resolve_arg "%USER_PATH%"

if defined EXE_PATH (
  set "TARGET=%EXE_PATH%"
  set "BAK=%EXE_PATH%.orig_zh_bak"
) else if defined GAME_DIR (
  set "TARGET=%GAME_DIR%"
  set "BAK=%GAME_DIR%\pigeon.exe.orig_zh_bak"
) else (
  echo [ERROR] pigeon.exe not found.
  echo         Place this folder inside the game's "game" directory, or pass
  echo         the path of the game's "game" directory as an argument.
  goto :fail
)

echo [TARGET] %TARGET%

if defined EXE_PATH (
  %PY% "%HERE%patch.py" --exe "%EXE_PATH%"
) else (
  %PY% "%HERE%patch.py" --game-dir "%GAME_DIR%"
)
if errorlevel 1 goto :fail
echo.
echo [DONE] Patch applied. You can now launch the game from Steam.
pause
exit /b 0

:autodetect
rem Case 1: this script sits directly in the game dir (next to pigeon.exe)
if exist "%HERE%pigeon.exe" (
  set "GAME_DIR=%HERE%"
  exit /b 0
)
rem Case 2: this folder is inside the game's "game" dir (recommended)
if exist "%HERE%..\pigeon.exe" (
  for %%I in ("%HERE%..") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 3: this folder is inside the game root (parent of "game")
if exist "%HERE%..\game\pigeon.exe" (
  for %%I in ("%HERE%..\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 4: this folder is inside "steamapps\common\Pigeon Agents"
if exist "%HERE%..\..\game\pigeon.exe" (
  for %%I in ("%HERE%..\..\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 5: common Steam library locations
for %%D in (
  "G:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "D:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "E:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "F:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "C:\Program Files (x86)\Steam\steamapps\common\Pigeon Agents\game"
  "C:\Program Files\Steam\steamapps\common\Pigeon Agents\game"
) do (
  if not defined GAME_DIR if exist "%%~D\pigeon.exe" set "GAME_DIR=%%~D"
)
exit /b 0

:resolve_arg
set "ARG="
for /f "delims=" %%A in ("%~1") do set "ARG=%%~A"
if not defined ARG exit /b 1
for %%F in ("%ARG%") do (
  if /i "%%~nxF"=="pigeon.exe" if exist "%%~F" set "EXE_PATH=%%~fF"
)
if defined EXE_PATH exit /b 0
if exist "%ARG%\pigeon.exe" (
  for %%I in ("%ARG%") do set "GAME_DIR=%%~fI"
  exit /b 0
)
if exist "%ARG%\game\pigeon.exe" (
  for %%I in ("%ARG%\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
exit /b 1

:fail
echo.
echo [ABORTED] No changes were made.
pause
exit /b 1
```

</details>

<details>
<summary>还原.bat（CRLF / ASCII）</summary>

```bat
@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul 2>&1
set "PYTHONIOENCODING=utf-8"
set "PYTHONUTF8=1"
cd /d "%~dp0"
set "HERE=%~dp0"
set "GAME_DIR="
set "EXE_PATH="
set "PY="

echo.
echo ==================================================
echo   Pigeon Agents Chinese Patch - RESTORE
echo ==================================================
echo.

py -3 -c "import sys" >nul 2>&1
if not errorlevel 1 set "PY=py -3"
if not defined PY (
  python -c "import sys" >nul 2>&1
  if not errorlevel 1 set "PY=python"
)
if not defined PY (
  python3 -c "import sys" >nul 2>&1
  if not errorlevel 1 set "PY=python3"
)
if not defined PY (
  echo [ERROR] Python 3 was not found.
  echo         Install Python 3 from https://www.python.org and enable "Add Python to PATH".
  goto :fail
)
echo [OK] Python: %PY%

if not "%~1"=="" (
  call :resolve_arg "%~1"
) else (
  echo [INFO] Auto-detecting game directory ...
  call :autodetect
)

if not defined GAME_DIR if not defined EXE_PATH (
  echo.
  echo [INPUT] pigeon.exe was not found automatically.
  echo         Drag and drop the game folder ^("game"^) or pigeon.exe into this
  echo         window, or type the full path, then press Enter:
  set "USER_PATH="
  set /p "USER_PATH=> "
)
for /f "delims=" %%A in ("%USER_PATH%") do set "USER_PATH=%%~A"
if defined USER_PATH call :resolve_arg "%USER_PATH%"

if defined EXE_PATH (
  set "TARGET=%EXE_PATH%"
  set "BAK=%EXE_PATH%.orig_zh_bak"
) else if defined GAME_DIR (
  set "TARGET=%GAME_DIR%"
  set "BAK=%GAME_DIR%\pigeon.exe.orig_zh_bak"
) else (
  echo [ERROR] pigeon.exe not found.
  echo         Place this folder inside the game's "game" directory, or pass
  echo         the path of the game's "game" directory as an argument.
  goto :fail
)

echo [TARGET] %TARGET%

if not exist "%BAK%" (
  echo [ERROR] Backup not found: %BAK%
  echo         Run "Apply Patch" first, or verify the game directory.
  goto :fail
)
if defined EXE_PATH (
  %PY% "%HERE%patch.py" --restore --exe "%EXE_PATH%"
) else (
  %PY% "%HERE%patch.py" --restore --game-dir "%GAME_DIR%"
)
if errorlevel 1 goto :fail
echo.
echo [DONE] Original pigeon.exe restored.
pause
exit /b 0

:autodetect
rem Case 1: this script sits directly in the game dir (next to pigeon.exe)
if exist "%HERE%pigeon.exe" (
  set "GAME_DIR=%HERE%"
  exit /b 0
)
rem Case 2: this folder is inside the game's "game" dir (recommended)
if exist "%HERE%..\pigeon.exe" (
  for %%I in ("%HERE%..") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 3: this folder is inside the game root (parent of "game")
if exist "%HERE%..\game\pigeon.exe" (
  for %%I in ("%HERE%..\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 4: this folder is inside "steamapps\common\Pigeon Agents"
if exist "%HERE%..\..\game\pigeon.exe" (
  for %%I in ("%HERE%..\..\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 5: common Steam library locations
for %%D in (
  "G:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "D:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "E:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "F:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "C:\Program Files (x86)\Steam\steamapps\common\Pigeon Agents\game"
  "C:\Program Files\Steam\steamapps\common\Pigeon Agents\game"
) do (
  if not defined GAME_DIR if exist "%%~D\pigeon.exe" set "GAME_DIR=%%~D"
)
exit /b 0

:resolve_arg
set "ARG="
for /f "delims=" %%A in ("%~1") do set "ARG=%%~A"
if not defined ARG exit /b 1
for %%F in ("%ARG%") do (
  if /i "%%~nxF"=="pigeon.exe" if exist "%%~F" set "EXE_PATH=%%~fF"
)
if defined EXE_PATH exit /b 0
if exist "%ARG%\pigeon.exe" (
  for %%I in ("%ARG%") do set "GAME_DIR=%%~fI"
  exit /b 0
)
if exist "%ARG%\game\pigeon.exe" (
  for %%I in ("%ARG%\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
exit /b 1

:fail
echo.
echo [ABORTED] No changes were made.
pause
exit /b 1
```

</details>

> 若通过 Git 提交这两个文件，建议在 `.gitattributes` 中加入 `*.bat text eol=crlf`，防止后续跨平台编辑再次把 CRLF 转成 LF。

---

## 6. 验证

在模拟的中文/含空格路径 `...\SteamLibrary\steamapps\common\Pigeon Agents\game\PigeonAgents-zh-1.0.0` 下逐项验证：

| 用例 | 输入方式 | 结果 |
|---|---|---|
| 用户实际放置方式，双击应用补丁 | 无参数 | 自动定位上一级 `game`，调用 `patch.py --game-dir` 成功 |
| 同目录双击还原 | 无参数 | 校验备份并调用 `--restore` 成功 |
| 拖放 `game` 文件夹到 bat | `%1` 为目录路径 | 正确解析含空格路径 |
| 拖放 `pigeon.exe` 到 bat | `%1` 为文件路径 | 自动切换为 `--exe` 模式 |
| 补丁放在无关目录，手输带引号路径 | `set /p` 输入 `"C:\...\Pigeon Agents\game"` | 去引号并正确定位 |
| ZIP 完整性 | 19 个条目 | `testzip()` 通过；仅 2 个 bat 与上游不同，其余字节一致 |
| 换行与编码校验 | 字节级检查 | 143 / 140 个 CRLF，0 个裸 LF，全部 ASCII |

---

## 7. 玩家使用说明（可直接放进 README）

1. 从 Steam 启动过一次《Pigeon Agents》，确认已生成 `game\pigeon.exe`。
2. 解压本补丁，把 `PigeonAgents-zh-1.0.0` 文件夹整个放进游戏安装目录下的 `game` 文件夹，例如：
   ```text
   <Steam 库>\steamapps\common\Pigeon Agents\game\PigeonAgents-zh-1.0.0\
   ```
3. 双击 `应用补丁.bat`，按提示等待完成即可（首次会自动备份 `pigeon.exe.orig_zh_bak`）。
4. 需要恢复英文或游戏更新前，双击同目录的 `还原.bat`。
5. 若补丁文件夹未放在 `game` 内，也可以直接把 `game` 文件夹或 `pigeon.exe` 拖到 bat 文件上。

---

## 8. 提交到上游的建议

若以 PR 形式提交给 [aokamudedao/PigeonAgents-zh](https://github.com/aokamudedao/PigeonAgents-zh/tree/main)：

- **改动范围**：仅 `应用补丁.bat`、`还原.bat`（可选追加 `.gitattributes`）；`patch.py`、`check.py`、`refs_idx.json`、`tr/*.tsv` 保持不变。
- **建议标题**：`fix: use CRLF line endings and auto-detect game dir in .bat scripts`
- **建议标签**：`bugfix`、`windows`
- **Issue 复现要点**：附上 `'/d' 不是内部或外部命令`、`'t' 不是内部或外部命令`、`需要 --game-dir 或 --exe` 三行报错，以及 `game\PigeonAgents-zh-1.0.0` 的放置路径。
- **回归检查**：在提交前确认编辑器未把 CRLF 自动转换回 LF；GitHub Web 编辑器保存的文本通常保持 LF，建议本地提交。

---

参考：[PigeonAgents-zh 上游仓库](https://github.com/aokamudedao/PigeonAgents-zh/tree/main) · [补丁原理与已知限制](https://github.com/aokamudedao/PigeonAgents-zh/blob/main/README.md)
