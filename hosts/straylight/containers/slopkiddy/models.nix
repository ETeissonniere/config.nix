{ lib }:
let
  toModels =
    family:
    {
      directory,
      model,
      mmproj,
      draft ? null,
      settings,
      presets,
    }:
    let
      file = fileName: "/models/text/${directory}/${fileName}";
    in
    lib.listToAttrs (
      map (
        preset:
        let
          contextWindow = preset.context * 1024;
        in
        {
          name = "${family}-${toString preset.context}K";
          value = {
            inherit contextWindow;
            settings = {
              model = file model;
              mmproj = file mmproj;
              parallel = preset.slots;
              ctx-size = contextWindow * preset.slots;
            }
            // lib.optionalAttrs (draft != null) { spec-draft-model = file draft; }
            // settings
            // preset.settings;
          };
        }
      ) presets
    );
  qwen4Settings = {
    temp = 1.0;
    top-p = 0.95;
    top-k = 20;
    min-p = 0.0;
    flash-attn = "on";
    n-cpu-moe = 40;
    spec-type = "draft-mtp";
    spec-draft-sampling = "probabilistic";
    spec-draft-type-k = "f16";
    spec-draft-type-v = "f16";
    spec-draft-n-ubatch = 128;
  };
in
lib.concatMapAttrs toModels {
  Inkling-2-Mini = {
    directory = "Inkling-2-Mini-UD-Q4_K_XL";
    # Unsloth's Mainline_Support file, renamed from .gguf_file to .gguf.
    model = "Inkling-2-Mini-UD-Q4_K_XL.gguf";
    mmproj = "mmproj-F16.gguf";
    settings = {
      temp = 1.0;
      top-p = 1.0;
      top-k = 0;
      min-p = 0.0;
      flash-attn = "on";
      cache-type-k = "q8_0";
      cache-type-v = "q8_0";
      moe-cache-cpu-share = 0.75;
    };
    presets = [
      {
        context = 32;
        slots = 2;
        settings = {
          override-tensor = "blk\\.([0-2]|1[89]|2[0-3])\\.ffn_.*_exps=CPU";
          moe-cache-mib = 2048;
          ubatch-size = 1024;
        };
      }
      {
        context = 128;
        slots = 1;
        settings = {
          cache-type-k = "q4_0";
          cache-type-v = "q4_0";
          override-tensor = "blk\\.([0-2]|1[89]|2[0-3])\\.ffn_.*_exps=CPU";
          moe-cache-mib = 1536;
          ubatch-size = 1024;
        };
      }
      {
        context = 256;
        slots = 1;
        settings = {
          cache-type-k = "q4_0";
          cache-type-v = "q4_0";
          override-tensor = "blk\\.([0-5]|1[89]|2[0-3])\\.ffn_.*_exps=CPU";
          moe-cache-mib = 1792;
          ubatch-size = 512;
        };
      }
    ];
  };
  "NemoChonk-Nano-95B" = {
    directory = "NemoChonk-Nano-95B-A7B-Preview-MXFP4";
    model = "NemoChonk-Nano-95B-A7B-Preview-MXFP4.gguf";
    mmproj = "mmproj-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf";
    settings = {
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
    presets = [
      {
        context = 128;
        slots = 1;
        settings = {
          cache-type-k = "f16";
          cache-type-v = "f16";
        };
      }
      {
        context = 512;
        slots = 1;
        settings = {
          cache-type-k = "q8_0";
          cache-type-v = "q8_0";
        };
      }
      {
        context = 1024;
        slots = 1;
        settings = {
          cache-type-k = "q4_0";
          cache-type-v = "q4_0";
        };
      }
    ];
  };
  "Nemotron-3.5-Bolt-74B" = {
    directory = "Nemotron-3.5-Bolt-74B-A9B";
    model = "NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
    mmproj = "mmproj-NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
    settings = {
      flash-attn = "on";
      cache-type-k = "f16";
      cache-type-v = "f16";
      ubatch-size = 2048;
    };
    presets = [
      {
        context = 32;
        slots = 2;
        settings = {
          override-tensor = "blk\\.(2[138]|3[02479]|4[1358]|5[046]|7[02469]|8[1357])\\.ffn_.*_exps=CPU";
          moe-cache-mib = 2816;
        };
      }
      {
        context = 128;
        slots = 1;
        settings = {
          override-tensor = "blk\\.(2[138]|3[02479]|4[1358]|5[046]|7[02469]|8[1357])\\.ffn_.*_exps=CPU";
          moe-cache-mib = 2096;
        };
      }
      {
        context = 256;
        slots = 1;
        settings = {
          override-tensor = "blk\\.(8|1[79]|2[138]|3[02479]|4[1358]|5[0469]|6[13]|7[02469]|8[1357])\\.ffn_.*_exps=CPU";
          moe-cache-mib = 2448;
        };
      }
    ];
  };
  "Qwen4-35B-A3B" = {
    directory = "Qwen4-35B-A3B-UD-Q4_K_XL";
    model = "Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
    mmproj = "mmproj-F16.gguf";
    settings = qwen4Settings;
    presets = [
      {
        context = 128;
        slots = 1;
        settings = {
          cache-type-k = "f16";
          cache-type-v = "f16";
          spec-draft-n-max = 1;
          moe-cache-mib = 5712;
          ubatch-size = 2048;
        };
      }
      {
        context = 512;
        slots = 1;
        settings = {
          cache-type-k = "q4_0";
          cache-type-v = "q4_0";
          spec-draft-n-max = 2;
          moe-cache-mib = 2816;
          ubatch-size = 768;
          batch-size = 1536;
        };
      }
    ];
  };
  "Qwen4-35B-A3B-Heretic" = {
    directory = "Qwen4-35B-A3B-Heretic-Q4_K_M";
    model = "Qwen4-35B-A3B-Heretic-Q4_K_M.gguf";
    mmproj = "mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf";
    draft = "mtp-Qwen4-35B-A3B-Heretic-Q8_0.gguf";
    settings = qwen4Settings;
    presets = [
      {
        context = 128;
        slots = 1;
        settings = {
          cache-type-k = "f16";
          cache-type-v = "f16";
          spec-draft-n-max = 1;
          moe-cache-mib = 5280;
          ubatch-size = 2048;
        };
      }
      {
        context = 512;
        slots = 1;
        settings = {
          cache-type-k = "q4_0";
          cache-type-v = "q4_0";
          spec-draft-n-max = 2;
          spec-draft-cpu-moe = true;
          moe-cache-mib = 3136;
          ubatch-size = 768;
          batch-size = 1536;
        };
      }
    ];
  };
}
