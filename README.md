# 今天吃什么

一个用 [TUM-Dev/eat-api](https://github.com/TUM-Dev/eat-api) 做的手机优先 PWA。它会按今天的日期计算 ISO 周数，读取对应食堂的 JSON 菜单，并给出一道随机推荐。

菜单原文来自 eat-api 的英文路径，例如 `/en/mensa-garching/2026/18.json`。应用会把英文菜名动态翻译成中文，并把翻译结果缓存在手机本地；标签和菜品分类用应用内置映射翻译。

菜单数据来自 [TUM-Dev/eat-api](https://github.com/TUM-Dev/eat-api)。这是个人自用项目，非官方应用。

## 本地运行

```sh
python3 -m http.server 4173
```

然后打开 `http://localhost:4173`。

## iPhone 使用

1. 用 Safari 打开部署后的网页地址，或本机同网络下的 `http://<电脑局域网 IP>:4173`。
2. 点分享按钮。
3. 选择“添加到主屏幕”。

## 为什么选 PWA

PWA 不需要 Apple Developer 账号、Xcode 签名或 App Store 发布，仍然可以像 app 一样从主屏幕打开。快捷指令也能做，但复杂菜单展示、筛选和缓存会比较别扭；原生 iOS app 更顺手但成本明显更高。
