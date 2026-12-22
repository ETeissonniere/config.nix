{ lib }:
let
  toModels =
    family:
    { settings, contexts }:
    lib.mapAttrs' (
      size: overrides:
      let
        contextWindow = lib.toInt size * 1024;
        flags = {
          parallel = 1;
        }
        // settings
        // overrides;
      in
      lib.nameValuePair "${family}-${size}K" {
        inherit contextWindow;
        settings = flags // {
          ctx-size = contextWindow * flags.parallel;
        };
      }
    ) contexts;
  qwen4Settings = {
    temp = 1.0;
    top-p = 0.95;
    top-k = 20;
    min-p = 0.0;
    flash-attn = "on";
    n-cpu-moe = 40;
    spec-type = "draft-mtp";
    spec-draft-sampling = "probabilistic";
    spec-draft-n-ubatch = 128;
  };
in
lib.concatMapAttrs toModels {
  Inkling-2-Mini = {
    settings = {
      # Unsloth's Mainline_Support file, renamed from .gguf_file to .gguf.
      model = "/models/text/Inkling-2-Mini-UD-Q4_K_XL/Inkling-2-Mini-UD-Q4_K_XL.gguf";
      mmproj = "/models/text/Inkling-2-Mini-UD-Q4_K_XL/mmproj-F16.gguf";
      temp = 1.0;
      top-p = 1.0;
      top-k = 0;
      min-p = 0.0;
      flash-attn = "on";
      cache-type-k = "q4_0";
      cache-type-v = "q4_0";
      moe-cache-cpu-share = 0.75;
      override-tensor = "blk\\.([0-2]|1[89]|2[0-3])\\.ffn_.*_exps=CPU";
      ubatch-size = 1024;
    };
    contexts = {
      "32" = {
        parallel = 2;
        cache-type-k = "q8_0";
        cache-type-v = "q8_0";
        moe-cache-mib = 2048;
      };
      "128".moe-cache-mib = 1536;
      "256" = {
        override-tensor = "blk\\.([0-5]|1[89]|2[0-3])\\.ffn_.*_exps=CPU";
        moe-cache-mib = 1792;
        ubatch-size = 512;
      };
    };
  };
  NemoChonk-Nano-95B = {
    settings = {
      model = "/models/text/NemoChonk-Nano-95B-A7B-Preview-MXFP4/NemoChonk-Nano-95B-A7B-Preview-MXFP4.gguf";
      mmproj = "/models/text/NemoChonk-Nano-95B-A7B-Preview-MXFP4/mmproj-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf";
      temp = 1.0;
      top-p = 1.0;
      top-k = 0;
      min-p = 0.005;
      flash-attn = "on";
      no-mmproj-offload = true;
      load-mode = "dio";
      fit-target = 1024;
      moe-cache-fit = true;
      moe-cache-cpu-share = 0.75;
    };
    contexts = {
      "128" = { };
      "512" = {
        cache-type-k = "q8_0";
        cache-type-v = "q8_0";
      };
      "1024" = {
        cache-type-k = "q4_0";
        cache-type-v = "q4_0";
      };
    };
  };
  "Nemotron-3.5-Bolt-74B" = {
    settings = {
      model = "/models/text/Nemotron-3.5-Bolt-74B-A9B/NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
      mmproj = "/models/text/Nemotron-3.5-Bolt-74B-A9B/mmproj-NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
      flash-attn = "on";
      ubatch-size = 2048;
      override-tensor = "blk\\.(2[138]|3[02479]|4[1358]|5[046]|7[02469]|8[1357])\\.ffn_.*_exps=CPU";
    };
    contexts = {
      "32" = {
        parallel = 2;
        moe-cache-mib = 2816;
      };
      "128".moe-cache-mib = 2096;
      "256" = {
        override-tensor = "blk\\.(8|1[79]|2[138]|3[02479]|4[1358]|5[0469]|6[13]|7[02469]|8[1357])\\.ffn_.*_exps=CPU";
        moe-cache-mib = 2448;
      };
    };
  };
  Qwen4-35B-A3B = {
    settings = qwen4Settings // {
      model = "/models/text/Qwen4-35B-A3B-UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
      mmproj = "/models/text/Qwen4-35B-A3B-UD-Q4_K_XL/mmproj-F16.gguf";
    };
    contexts = {
      "128" = {
        spec-draft-n-max = 1;
        moe-cache-mib = 5712;
        ubatch-size = 2048;
      };
      "512" = {
        cache-type-k = "q4_0";
        cache-type-v = "q4_0";
        spec-draft-n-max = 2;
        moe-cache-mib = 2816;
        ubatch-size = 768;
        batch-size = 1536;
      };
    };
  };
  Qwen4-35B-A3B-Heretic = {
    settings = qwen4Settings // {
      model = "/models/text/Qwen4-35B-A3B-Heretic-Q4_K_M/Qwen4-35B-A3B-Heretic-Q4_K_M.gguf";
      mmproj = "/models/text/Qwen4-35B-A3B-Heretic-Q4_K_M/mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf";
      spec-draft-model = "/models/text/Qwen4-35B-A3B-Heretic-Q4_K_M/mtp-Qwen4-35B-A3B-Heretic-Q8_0.gguf";
    };
    contexts = {
      "128" = {
        spec-draft-n-max = 1;
        moe-cache-mib = 5280;
        ubatch-size = 2048;
      };
      "512" = {
        cache-type-k = "q4_0";
        cache-type-v = "q4_0";
        spec-draft-n-max = 2;
        spec-draft-cpu-moe = true;
        moe-cache-mib = 3136;
        ubatch-size = 768;
        batch-size = 1536;
      };
    };
  };
}
