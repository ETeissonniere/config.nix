# The weights are downloaded by hand. `source` and `from` record where a file
# came from; nothing reads them.
let
  withPaths = directory: builtins.mapAttrs (_: file: file // { path = "${directory}/${file.name}"; });
in
{
  text =
    builtins.mapAttrs (_: model: model // { files = withPaths "text/${model.directory}" model.files; })
      {
        Inkling-2-Mini = {
          source = {
            repo = "unsloth/Inkling-2-Mini-GGUF";
            revision = "8078d149286eec7193795413b9e0643da6d11fa1";
          };
          directory = "Inkling-2-Mini-UD-Q4_K_XL";
          files = {
            model = {
              name = "Inkling-2-Mini-UD-Q4_K_XL.gguf";
              from = "Mainline_Support/Inkling-2-Mini-UD-Q4_K_XL.gguf_file";
            };
            mmproj.name = "mmproj-F16.gguf";
            draft.name = "dspark-Inkling-2-Mini-Q8_0.gguf";
          };
          settings = ''
            temp = 1.0
            top-p = 1.0
            top-k = 0
            min-p = 0.0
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
              slots = 2;
              contexts = [ 32 ];
            }
            # Without flash attention, a 128K batch-512 compute buffer outgrows the GPU.
            {
              slots = 1;
              contexts = [ 128 ];
              settings = "ubatch-size = 128";
            }
          ];
        };
        "Nemotron-3.5-Bolt-74B" = {
          source = {
            repo = "nvidia/NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB-GGUF";
            revision = "e0fecb69cb3e5e4c5e8a056fa2aec98c78e91246";
          };
          directory = "Nemotron-3.5-Bolt-74B-A9B";
          files = {
            model.name = "NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
            mmproj.name = "mmproj-NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB.gguf";
          };
        };
        "Qwen3.8-27B-Q3" = {
          directory = "Qwen3.8-27B-Uncensored-Q3_K_M";
          files = {
            model.name = "Qwen3.8-27B-Uncensored-Q3_K_M.gguf";
            mmproj.name = "mmproj-f16.gguf";
          };
        };
      };

  images = withPaths "images" {
    diffusion-model.name = "diffusion_models/qwen-image-2.1-turbo.safetensors";
    llm.name = "text_encoders/qwen-image-2.1-turbo-text.safetensors";
    vae = {
      source = {
        repo = "Comfy-Org/Qwen-Image-2.1";
        revision = "aacf31a6d48e707f352ecba714cee0680da3479b";
      };
      name = "vae/qwen_image_2.1_vae_bf16.safetensors";
    };
  };
}
