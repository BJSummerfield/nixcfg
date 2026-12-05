{
  provider = "redtruck";
  baseUrl = "https://llm.mist-gamma.ts.net:8443/v1";

  models = {
    "Qwen3.8-27B-NVFP4" = {
      displayName = "Qwen3.8 27B NVFP4 (redtruck)";

      reasoning = true;
      headroom = 4096;
      maxTokens = 32768;
      thinkingLevels = {
        minimal = "medium";
        low = "medium";
        medium = "medium";
        high = "xhigh";
        xhigh = "xhigh";
        max = "xhigh";
      };
      ninfer = {
        artifact = {
          repo = "neroued/Qwen3.8-27B-nvfp4-NInfer";
          revision = "f0b43ad436b9fa8142c6ed6647c470a6fe409484";
          file = "qwen3_8_27b_nvfp4.ninfer";
          hash = "sha256-dNLFcUXm/xHR0vqnlZRHf5vJA6YRrx+yAhgYn7u3fYI=";
        };
        maxContext = 245760;
        maxConcurrency = 4;
        kvDtype = "k8v4";
        prefillChunk = 2048;
        spec = "dflash2";
        draftTokens = 7;
        proposalHead = "optimized";
        hostCacheMib = 26624;
        pendingTimeoutMs = 600000;
        defaultMaxTokens = 8192;
        vision = true;
        extraArgs = [ ];
      };
    };

    "Qwen4-35B-A3B" = {
      displayName = "Qwen4 35B A3B (redtruck)";

      reasoning = true;
      headroom = 4096;
      maxTokens = 32768;
      thinkingLevels = {
        minimal = "high";
        low = "high";
        medium = "high";
        high = "xhigh";
        xhigh = "xhigh";
        max = "xhigh";
      };
      ninfer = {
        artifact = {
          repo = "neroued/Qwen4-35B-A3B-NInfer";
          revision = "9d2d7d030a6266a15daec5eb447374420c244a95";
          file = "qwen4_35b_a3b.ninfer";
          hash = "sha256-6aVr46QKCXajyxpv6dm//NjaRK/Pctltru1R9eGFTYU=";
        };
        maxContext = 245760;
        maxConcurrency = 4;
        kvDtype = "fp8";
        prefillChunk = 4096;
        spec = "mtp";
        draftTokens = 3;
        proposalHead = "optimized";
        hostCacheMib = 16384;
        pendingTimeoutMs = 600000;
        defaultMaxTokens = 8192;
        vision = true;
        extraArgs = [ ];
      };
    };
  };

  enabled = [ "Qwen4-35B-A3B" ];
  default = "Qwen4-35B-A3B";
}
