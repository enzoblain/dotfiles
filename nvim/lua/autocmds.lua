require "nvchad.autocmds"

vim.api.nvim_create_autocmd("BufWritePre", {
  callback = function(args)
    if args.match:match("^%w%w+:[\\/][\\/]") then return end
    local dir = vim.fn.fnamemodify(vim.uv.fs_realpath(args.match) or args.match, ":p:h")
    vim.fn.mkdir(dir, "p")
  end,
})

vim.filetype.add { extension = { tla = "tla", thy = "isabelle" } }

vim.api.nvim_create_autocmd("FileType", {
  pattern = "tla",
  callback = function(args)
    vim.bo[args.buf].makeprg = "tlc %:t:r"
    vim.bo[args.buf].commentstring = "\\* %s"
  end,
})
