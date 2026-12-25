# DutyWidget

极简排班（cn.qsfty.duty 6.5.0）去广告包用的**小组件扩展**。不依赖 App Group，免费签名下也能用。

## 构建

本仓库已由 GitHub Actions 自动构建，无需本地操作。打开 `https://github.com/qianxinwell/duty-widget/actions`，
等 `build-widget` 跑完（约 5 分钟），下载 artifact `widgetExtension-appex` 即可。

## 小组件配置

装好后长按小组件 → 编辑小组件，填写：

- 起始日期：周期第 1 天
- 班次序列：逗号分隔，每天一个，如 `白,白,夜,夜,休,休`
- 班次时间：如 `白:08:00-20:00;夜:20:00-08:00`（可留空）

## 限制

免费签名无法使用 App Group，小组件内的排班配置独立于主 App，主 App 里改排班不会同步到小组件。
