return {
  "HakonHarnes/img-clip.nvim",
  event = "VeryLazy",
  opts = {
    default = {
      dir_path = "./assets", --图片保存目录
      embed_image_as_base64 = false,
      prompt_for_file_name = false,
    }
  },
  keys = {
    { "<leader>pi", "<cmd>PasteImage<cr>", desc = "Paste image from clipboard" }
  }
}
