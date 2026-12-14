# vim-mdview

在本机 Vim 里边写 Markdown 边看排版。左侧是原文，右侧是不可编辑的预览。输入暂停后自动刷新，未保存的修改也会显示。滚动和光标移动会立即双向同步。插件不启动浏览器或 HTTP 服务，不下载图片。

## 先试用

在插件目录运行以下命令。它会打开自带的中文示例，跳过个人 vimrc，不安装插件。

```sh
vim -Nu NONE -i NONE -n -S demo.vim
```

移动到第 17 行的“高铁”，另一侧会标出对应的字。试试用 `zz` 居中、用 `Ctrl-E` 或 `Ctrl-Y` 逐行滚动，再切到预览移动光标。

在第 4 行末尾输入 `**重点**`，右侧会显示加粗的“重点”。按 Esc，再按 Ctrl-W l 切到右侧。移动到任意段落，按回车跳回源码。用 `:qa!` 退出这次试用并放弃示例中的改动。

本机测试环境为 macOS、UTF-8 终端、Vim 9.1 和带 Lua 的 Pandoc 3.8.3。Vim 要支持 job、channel、timers、textprop 和 prop_add_list()。Lua 代码由 Pandoc 运行，Vim 无需内置 Lua。尚未适配 Neovim。

## 安装

首次安装时，任选一种方式即可。如果 `~/.vim/pack/local/start/vim-mdview` 已存在，请先检查已有安装。

### 从 Git 仓库安装

```sh
git clone https://github.com/ZongwuWang/vim-mdview.git ~/.vim/pack/local/start/vim-mdview
```

### 从压缩包安装

下载并解压后，在包含 `vim-mdview` 的上级目录执行以下命令。

```sh
mkdir -p ~/.vim/pack/local/start
cp -R vim-mdview ~/.vim/pack/local/start/
```

## 使用

重启 Vim，打开 Markdown 文件，执行 `:MDPreview`。在 Vim 里运行 `:echo exepath('pandoc')` 可以查看实际使用的 Pandoc 路径。如果找不到，可在 vimrc 里设置绝对路径。

| 操作 | 效果 |
| --- | --- |
| `:MDPreview` | 在右侧打开预览，已打开时关闭 |
| `:MDPreview!` | 在下方打开预览，已打开时关闭 |
| `:MDPreviewSync` | 暂停或恢复当前窗口对的双向同步，恢复时以当前窗口为准 |
| `:MDPreviewRefresh` | 立即重新渲染当前预览 |
| `:MDPreviewClose` | 从任意一侧关闭当前预览 |
| 预览中的回车 / q | 跳回对应源行 / 关闭预览 |

可选的 vimrc 配置如下。插件默认不占用源码窗口的快捷键。

```vim
let g:mdview_delay = 160
let g:mdview_sync = 1
let g:mdview_pad = 1
" 可用自定义高亮替换默认的反色光标
" highlight MDViewPeer cterm=bold ctermbg=6 ctermfg=0
" let g:mdview_pandoc = '/opt/homebrew/bin/pandoc'
augroup UserMDView
  autocmd!
  autocmd FileType markdown nnoremap <silent><buffer> <leader>mp :MDPreview<CR>
augroup END
```

## 数学公式

在 Markdown 中用 `$...$` 写行内公式，用 `$$...$$` 写独立公式。也可以使用标记为 `math` 的围栏代码块。普通行内代码和其他语言的代码块保留原文。

```markdown
阈值为 $\theta_i$，误差为 $2.9\times10^{-6}$。

$$\boxed{C_{i+1}=\frac{X_i-m_i\theta_i}{2}}$$

$$
\theta_i=\begin{cases}
N/2, & i\le 10 \\
N/4, & i>10
\end{cases}
$$
```

行内公式和表格使用紧凑写法，例如 `θᵢ`、`2.9×10⁻⁶`。独立公式按终端宽度排版，支持上下排列的分式、求和上下限、根号、矩阵、分段函数和方框。缩放分屏后会重新排版。源码中的单行公式占据多个预览行时，光标优先对齐公式主行，预览中的各行均可用回车跳回源码。

`renderer/formula.lua` 在本机用 Pandoc 把 TeX 转成 MathML，再用 Unicode 字符和空格排版。无需另外安装 TeX 或启动浏览器。窄窗口下公式会分段或改用单行写法。字符集没有对应上下标时会保留 `_`、`^` 和分组括号。遇到未写完或不支持的命令时，预览保留公式文本。建议使用支持数学符号的等宽字体，可通过 `MDViewMath` 调整公式颜色。

## 两侧怎样对齐

- 在任一侧移动光标，另一侧用反色方块标出对应文字。Vim 的输入焦点仍留在当前窗口。光标落在隐藏的语法标记或链接网址上时，预览会选取相邻的可见文字。
- 在任一侧上下滚动、翻页或调整分屏宽度时，插件先匹配窗口首行，再按光标距窗口顶部的实际屏幕行数校正。滚动和光标移动直接使用已有映射，无需等待 Pandoc。修改文本后，新映射随预览刷新生效。
- 长链接和 Markdown 标记可能使源码多折几行。为了让下文尽量对齐，Vim 9.1 下插件会在预览中补虚拟空行，不改动源码，也不会把这些空行复制进剪贴板。若想保留紧凑排版，可在打开预览前设置 `let g:mdview_pad = 0`。
- 需要独立阅读时，执行 `:MDPreviewSync`。此时仍会更新内容，回车仍可跳回源码。要默认关闭同步，可以在 vimrc 中写入 `let g:mdview_sync = 0`。

## 工作原理

1. `plugin/mdview.vim` 注册命令。`autoload/mdview.vim` 创建独立的 nofile 缓冲区，关闭交换文件和 modeline，显示预览时锁定编辑。
2. `TextChanged`、`TextChangedI` 和 `TextChangedP` 重置计时器。默认等待 160 毫秒，再用 `job_start()` 把源码缓冲区送入 Pandoc 标准输入。新请求会取消旧任务，回调还会核对请求编号和 `changedtick`。
3. Pandoc 以 `gfm+sourcepos` 解析文档。`renderer/mdview.lua` 遍历语法树，输出 JSON，其中 `lines` 为纯文本行，`styles` 为按样式分组的 UTF-8 字节范围，`origins` 为每个预览行对应的源码行号，`anchors` 保存源码和预览之间的字符范围。中文表格按显示宽度对齐。
4. Vim 用 `setbufline()` 写入预览，用 `prop_add_list()` 批量高亮。`autoload/mdview/sync.vim` 监听 `CursorMoved`、`CursorMovedI` 和 `WinScrolled`，通过二分查找定位预览行，在光标所在行把字符位置换算为字节列。两边的窗口状态用于区分手动滚动与插件刚完成的滚动，防止互相触发。

相关接口见 [Pandoc Lua 自定义 writer](https://pandoc.org/custom-writers.html)、[Vim 异步任务](https://vimhelp.org/channel.txt.html) 和 [Vim 文本属性](https://vimhelp.org/textprop.txt.html)。

## 呈现范围

- 支持标题、强调、删除线、引用、列表、任务、管道表格、分隔线和代码块。保留段落内的源文件换行，方便对照编辑。
- 链接显示文字，图片显示说明或路径。数学公式在终端内排版，Mermaid 显示代码。HTML 不执行。实际颜色和字形取决于终端与配色方案。
- 两侧的文字列按内容对应，横向列号可能不同。预览折行更多、超长行跨屏、折叠、复杂表格、脚注和一行对应多行时，首尾可见范围可能存在差异，优先对齐光标所在屏幕行。
- 每个源缓冲区对应一个预览。每次刷新会启动 Pandoc 并渲染全文。长文可将 `g:mdview_delay` 调高至 350 毫秒以减少频繁重启。

## 测试

在插件根目录执行以下命令。成功时退出码为 0。测试会打开自带示例并修改内存中的内容，不写入示例文件。

```sh
vim -Nu NONE -i NONE -n -es -V1 -S test/smoke.vim
vim -Nu NONE -i NONE -n -es -V1 -S test/math.vim
```


在普通终端运行以下命令测试双向光标、纯滚动、长链接折行、分屏缩放、暂停恢复与关闭清理。该测试会设置 Vim 的测试窗口为 112 列、25 行，需要真实屏幕布局。

```sh
vim -Nu NONE -i NONE -n -S test/sync.vim
```
