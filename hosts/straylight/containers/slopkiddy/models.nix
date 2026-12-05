# llama.cpp models, by preset name. Files live in /models/text/<directory>.
{
  Inkling-2-Mini = {
    directory = "Inkling-2-Mini-UD-Q4_K_XL";
    # Unsloth's Mainline_Support file, renamed from .gguf_file to .gguf.
    model = "Inkling-2-Mini-UD-Q4_K_XL.gguf";
    mmproj = "mmproj-F16.gguf";
    # Spilling experts of more than 31 looped layers to CPU grows the compute buffer to ~7 GiB.
    settings = ''
      temp = 1.0
      top-p = 1.0
      top-k = 0
      min-p = 0.0
      flash-attn = on
      cache-type-k = q8_0
      cache-type-v = q8_0
      override-tensor = blk\.(1[89]|[234][0-9])\.ffn_.*_exps=CPU
    '';
    presets = [
      {
        context = 32;
        slots = 2;
        settings = "ubatch-size = 256";
      }
      {
        context = 128;
        slots = 1;
        settings = ''
          cache-type-k = q4_0
          cache-type-v = q4_0
          ubatch-size = 256
        '';
      }
      {
        context = 256;
        slots = 1;
        settings = ''
          cache-type-k = q4_0
          cache-type-v = q4_0
          ubatch-size = 128
        '';
      }
    ];
  };
  "Nemotron-3.5-Bolt-74B" = {
    directory = "Nemotron-3.5-Bolt-74B-A9B";
    model = "NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
    mmproj = "mmproj-NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
    settings = ''
      cache-type-k = q8_0
      cache-type-v = q8_0
      n-cpu-moe = 88
    '';
    presets = [
      {
        context = 32;
        slots = 2;
        settings = ''
          moe-cache-mib = 7680
          ubatch-size = 1024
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
          moe-cache-mib = 5632
          ubatch-size = 2048
        '';
      }
    ];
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
        context = 128;
        slots = 1;
        settings = ''
          moe-cache-mib = 6656
          ubatch-size = 2048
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
  "Qwen4-35B-A3B-Heretic" = {
    directory = "Qwen4-35B-A3B-Heretic-Q4_K_M";
    model = "Qwen4-35B-A3B-Heretic-Q4_K_M.gguf";
    mmproj = "mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf";
    draft = "mtp-Qwen4-35B-A3B-Heretic-Q8_0.gguf";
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
        context = 128;
        slots = 1;
        settings = ''
          moe-cache-mib = 6656
          ubatch-size = 2048
        '';
      }
      {
        context = 512;
        slots = 1;
        draft = null;
        settings = ''
          cache-type-k = q4_0
          cache-type-v = q4_0
          spec-type = none
          moe-cache-mib = 4096
          ubatch-size = 1024
        '';
      }
    ];
  };
}
