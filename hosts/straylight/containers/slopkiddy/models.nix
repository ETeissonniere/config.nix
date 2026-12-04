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
      # Without flash attention, a 128K batch-512 compute buffer outgrows the GPU.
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
  "Qwen4-35B-A3B" = {
    directory = "Qwen4-35B-A3B-UD-Q4_K_XL";
    model = "Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
    mmproj = "mmproj-F16.gguf";
    settings = ''
      temp = 1.0
      top-p = 0.95
      top-k = 20
      min-p = 0.0
      cache-type-k = q8_0
      cache-type-v = q8_0
      n-cpu-moe = 40
      spec-type = draft-mtp
      spec-draft-n-max = 2
      spec-draft-n-ubatch = 128
    '';
    presets = [
      {
        context = 32;
        slots = 2;
        settings = ''
          moe-cache-mib = 8192
          ubatch-size = 2048
        '';
      }
      {
        context = 128;
        slots = 1;
        settings = ''
          moe-cache-mib = 6656
          ubatch-size = 2048
        '';
      }
      {
        context = 256;
        slots = 1;
        settings = ''
          moe-cache-mib = 4608
          ubatch-size = 1024
        '';
      }
      {
        context = 512;
        slots = 1;
        settings = ''
          cache-type-k = q4_0
          cache-type-v = q4_0
          n-cpu-moe = 41
          spec-type = none
          moe-cache-mib = 4096
          ubatch-size = 1024
        '';
      }
    ];
  };
}
