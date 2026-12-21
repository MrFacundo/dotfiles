return {
  {
    "daschw/leaf.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      local opts = {
        underlineStyle = "underline",
        commentStyle = "italic",
        functionStyle = "NONE",
        keywordStyle = "italic",
        statementStyle = "bold",
        typeStyle = "NONE",
        variablebuiltinStyle = "italic",
        transparent = false,
        colors = {},
        overrides = {},
        theme = "auto", -- "auto" uses vim.o.background, or set to "light" or "dark"
        contrast = "low", -- options: "low", "medium", "high"
      }

      require("leaf").setup(opts)
      vim.cmd("colorscheme leaf")

      -- Nvim >= 0.11 re-queries the terminal background on a theme update
      -- notification (DEC mode 2031) and updates 'background'. leaf.nvim
      -- resolves theme = "auto" only when loaded, so re-apply it on change.
      vim.api.nvim_create_autocmd("OptionSet", {
        group = vim.api.nvim_create_augroup("LeafFollowBackground", { clear = true }),
        pattern = "background",
        callback = function()
          require("leaf").setup(opts)
          vim.cmd("colorscheme leaf")
        end,
      })
    end,
  },
}
