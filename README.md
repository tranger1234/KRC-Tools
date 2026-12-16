# KRC Tools

酷狗 KRC 歌词文件修改工具（Windows 版，安卓版后续）。

## 功能

- 打开 `.krc` 文件（按钮选择或直接拖入窗口）
- 逐行编辑歌词文字，逐字时间戳自动保留
  - 字数不变：每个字的时间戳原样保留
  - 字数变化：按该行时长均匀重新分配逐字时间
- 歌手 / 歌名 / 专辑等元信息可改；`[hash:]`、`[total:]`、`[language:]` 等酷狗匹配字段原样保留不动
- 保存时原封回 `.krc`（krc1 头 + zlib 压缩 + 固定密钥 XOR，与酷狗原格式一致）
- 附带导出 LRC / TXT

## 使用

下载 Release 里的 `KRC-Tools-windows-x64.zip`，解压后运行 `KRCTools.exe`（已内置 VC++ 运行库，无需另装）。

## KRC 格式说明

文件头 `krc1`（4 字节），其后为歌词文本经 zlib 压缩、再用固定 16 字节密钥循环 XOR 的数据；解压后文本带 UTF-8 BOM，逐字时间戳形如 `[行开始ms,行时长ms]<字偏移ms,字时长ms,0>字`。

## 开发

Flutter 单代码库。`lib/krc.dart` 为编解码与文档模型，`test/krc_test.dart` 覆盖封→解→改→封往返验证。打 `v*` tag 触发 GitHub Actions 构建 Windows 包并发布 Release。
