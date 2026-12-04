-- GPU Profile: Hybrid AMD iGPU + NVIDIA dGPU Laptop
-- Keeps compositor light on AMD iGPU; offload apps to NVIDIA via prime-run
hl.env("LIBVA_DRIVER_NAME", "radeonsi")
hl.env("VDPAU_DRIVER", "radeonsi")
hl.env("__NV_PRIME_RENDER_OFFLOAD", "1")
hl.env("NVD_BACKEND", "direct")
