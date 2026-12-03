let
  withPaths = directory: builtins.mapAttrs (_: file: file // { path = "${directory}/${file.name}"; });
in
{
  text =
    builtins.mapAttrs (_: model: model // { files = withPaths "text/${model.directory}" model.files; })
      {
        Inkling-2-Mini = {
          directory = "Inkling-2-Mini-UD-Q4_K_XL";
          files = {
            # Unsloth's Mainline_Support file, renamed from .gguf_file to .gguf.
            model.name = "Inkling-2-Mini-UD-Q4_K_XL.gguf";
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
    vae.name = "vae/qwen_image_2.1_vae_bf16.safetensors";
  };
}
