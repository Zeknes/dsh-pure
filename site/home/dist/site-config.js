/* 作者只需修改本文件，填写方法见 site/home/README.md。
   所有内容会公开显示，请不要填写密钥或私人信息。图片放在 assets/author/。
   头像和二维码只能用本站的 assets/ 路径：页面的 CSP 只允许加载本站图片，外链图片显示不出来。
   空链接不会跳转；贡献者留空不会生成虚构姓名。保存后刷新网页生效。 */
window.DSH_GO_CONFIG = {
  // 分享元信息：填写后执行 npm run prepare:publish，写入静态 HTML。
  // 不更换品牌时保留标题、描述；siteUrl 填最终完整网址，目录网址以 / 结尾。
  metadata: {
    title: "DSH Pure · 万物皆插件，随身而行",
    description: "DSH Pure 是基于 DSH Go 的独立个人分支，在手机上使用 DeepSeek Harness、本机终端和远程主机。",
    siteUrl: "https://go.chimneys.ai/",
    shareImage: "assets/author/share.png", // 可选：本站图片或完整 HTTPS 图片地址，推荐 1200×630 PNG/JPEG
    shareImageAlt: "DSH Pure 的手机和平板界面：把 DeepSeek Harness 装进口袋"
  },
  author: {
    avatar: "assets/dsh-go.svg", // 换成 assets/author/avatar.png
    id: "Zeknes",
    message: "DSH Pure 是基于 ccch1mneyyy 的 DSH Go 的个人分支，保留本机引擎、远程主机和插件市场。"
  },
  download: {
    label: "下载 DSH Pure",
    platform: "Android 8.0+",
    title: "获取 DSH Pure",
    description: "DSH Pure 是独立个人分支，安装包和更新仅在 GitHub Releases 发布。",
    qrImage: "",
    qrNote: "",
    url: "https://github.com/Zeknes/dsh-pure/releases",
    urlLabel: "打开 GitHub Releases",
    altUrl: "",
    altLabel: ""
  },
  repository: {
    label: "github / Zeknes / dsh-pure",
    url: "https://github.com/Zeknes/dsh-pure"
  },
  // 三行从右向左滚动。每项可指定 row: 1、2 或 3；省略则轮流分配。
  // name 只用于无平台链接的姓名。平台对象的 label 是对应平台显示名。
  // 示例：{ name: "贡献者ID", row: 1 }
  // 示例：{ github: { label: "GitHub ID", url: "https://github.com/用户名" }, row: 2 }
  // 示例：{ bilibili: { label: "B站昵称", url: "https://space.bilibili.com/数字ID" } }
  // 同一项同时写 github、bilibili 即可得到「GitHub ID / B站昵称」。
  contributors: [
    { github: { label: "ccch1mneyyy", url: "https://github.com/ccch1mneyyy" }, row: 1 }
  ]
};
