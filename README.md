# WeChatGlass 液态玻璃底栏 (微信 8.0.80 / iOS 26.x)

效果:悬浮玻璃胶囊底栏 + 滑动选中块 + 点中间头像弹出 5x3 玻璃面板(两页);
微信「我 > 设置」最上方新增「液态玻璃」入口(开关 / 高度 / 边距)。

## v1.1 更新
- 底栏轮廓按视频逐像素实测还原:高 58pt、左右各留 33pt、顶边中间下凹 8.5pt、上圆角 17x11、下圆角 24x19,带外阴影和高光描边
- 弹出面板底边做成下凸弧(中间低 10pt),与底栏顶弧平行,行距/图标尺寸同视频
- 5 个槽铺满整条底栏,选中块 46x44pt
- 设置新增「中间图标」:系统图标 / 微信头像 / 自选图片(从相册选,作为取不到微信头像时的备用)

## 编译(没有 Mac 也行)
1. 新建 GitHub 仓库,把本目录全部文件(含 .github)上传
2. Actions → Build deb → Run workflow
3. 下载 artifact 里的 `.deb`

本地有 Theos 时: `make package FINALPACKAGE=1`

## 安装
用 lcsign 把 deb 注入微信 IPA 后签名安装。注入工具需带 CydiaSubstrate/ElleKit 支持(%hook 依赖)。

## 需要真机验证的地方(我没法在这里编译/运行)
- 微信底栏控制器类名按 *TabBarController 匹配;若 8.0.80 的底栏不是 UITabBar 体系,底栏不会出现
- 设置入口 hook 的是 NewSettingViewController 的 reloadTableData(WCTableViewManager 体系)
- 面板里的 weixin://dl/... 链接,钱包(wallet)那一条未确认,改 Tweak.xm 顶部 WCGItems 即可
- 「微信头像」靠 MMServiceCenter → CContactMgr → getSelfContact 取头像地址,8.0.80 若字段变了会失败,此时改用「自选图片」
- 未读红点、双击回顶等原生底栏功能被隐藏的原生 tabBar 承载,新底栏暂未接
