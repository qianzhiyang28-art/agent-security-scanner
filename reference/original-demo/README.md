# Nightgate Defense Demo 原始文件

本目录完整保留 Steam Demo 安装目录的文件结构，仅供 Cursor 对照玩法、数值、元数据和美术资源。

重点参考内容：

- `GameAssembly.dll` 与 `Nightgate_Defense_Data/il2cpp_data/Metadata/global-metadata.dat`：IL2CPP 类型与方法元数据。
- `Nightgate_Defense_Data/resources.assets*`：Unity 内置资源与序列化对象。
- `Nightgate_Defense_Data/StreamingAssets/yoo/DefaultPackage/`：YooAsset 资源包、清单和版本信息。
- `Nightgate_Defense_Data/globalgamemanagers*`：Unity 项目和场景相关数据。

这些文件属于原版 Demo 参考资料，不是 TapTap 移植版的运行资源。请勿把本目录加入 `.project/settings.json` 的 `asset_dirs`，也不要在 `scripts/` 中直接加载这里的 DLL 或资源包。
