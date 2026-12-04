# llama.cpp models, by preset name. Files live in /models/text/<directory>.
{
  Inkling-2-Mini = {
    directory = "Inkling-2-Mini-UD-Q4_K_XL";
    # Unsloth's Mainline_Support file, renamed from .gguf_file to .gguf.
    model = "Inkling-2-Mini-UD-Q4_K_XL.gguf";
    mmproj = "mmproj-F16.gguf";
    draft = "dspark-Inkling-2-Mini-Q8_0.gguf";
    settings = ''
      temp = 1.0
      top-p = 1.0
      top-k = 0
      min-p = 0.0
      flash-attn = on
      cache-type-k = q8_0
      cache-type-v = q8_0
      spec-type = draft-dspark
      spec-draft-n-max = 3
      spec-draft-type-k = q8_0
      spec-draft-type-v = q8_0
    '';
    presets = [
      # Two slots measured fastest: 50 t/s alone, 58 t/s across both.
      {
        context = 32;
        slots = 2;
      }
      # Sized before flash attention, when a 128K batch-512 compute buffer outgrew the GPU;
      # not yet remeasured with it on.
      {
        context = 128;
        slots = 1;
        settings = "ubatch-size = 128";
      }
    ];
  };
  "Nemotron-3.5-Bolt-74B" = {
    directory = "Nemotron-3.5-Bolt-74B-A9B";
    model = "NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
    mmproj = "mmproj-NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
  };
  "Qwen3.8-27B-Q3" = {
    directory = "Qwen3.8-27B-Uncensored-Q3_K_M";
    model = "Qwen3.8-27B-Uncensored-Q3_K_M.gguf";
    mmproj = "mmproj-f16.gguf";
  };
}
