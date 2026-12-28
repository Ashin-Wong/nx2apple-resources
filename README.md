# NX2apple 附件包 · 资源页

一个纯静态的附件包分享页，托管在 GitHub Pages 上，供用户一键复制网盘链接与提取码。

在线地址：https://ashin-wong.github.io/nx2apple-resources/

## 页面结构

- `index.html`：页面本体（纯 HTML + 内联 CSS/JS，无外部依赖、无构建步骤）
- `links.json`：**唯一需要日常维护的文件**，所有网盘链接都写在这里

## 怎么更新链接

改 `links.json` 即可，页面每次打开都会重新读取，不需要动 `index.html`。

```json
{
  "title": "NX2apple 附件包",
  "subtitle": "两个网盘内容一致，任选一个下载",
  "updatedAt": "2026-12-28",
  "links": [
    {
      "name": "百度网盘",
      "tag": "推荐",
      "url": "完整分享链接，带 ?pwd= 也可以",
      "pwd": "提取码",
      "accent": "#2b6cf6"
    }
  ]
}
```

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `title` / `subtitle` | 否 | 页面大标题与副标题 |
| `updatedAt` | 否 | 底部「最后更新」日期 |
| `links[].name` | 是 | 网盘名称 |
| `links[].url` | 是 | 完整分享链接 |
| `links[].pwd` | 否 | 提取码，不填则不显示提取码区块 |
| `links[].tag` | 否 | 右上角小标签，如「推荐」「备用」 |
| `links[].accent` | 否 | 卡片强调色 |

新增一个网盘，就在 `links` 数组里多加一个对象，页面会自动多出一张卡片。

## 部署

仓库 Settings → Pages → Source 选 `Deploy from a branch` → Branch `main` / `/ (root)`。

## 本地预览

页面用 `fetch` 读取 `links.json`，直接双击 `index.html` 读不到数据，需要起本地服务：

```bash
python -m http.server 8080
# 打开 http://localhost:8080
```
