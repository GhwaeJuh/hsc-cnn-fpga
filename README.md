# HSC-CNN: MNIST FPGA Inference Accelerator (RTL)

Verilog implementation of a **MNIST CNN inference accelerator** for **Xilinx Zynq-7020 PL**.

This repository focuses on **hardware architecture and RTL** — network scheduling, HSC random-encoding multiply, MAC tree, and controller data paths.  
**Quantized weights / PyTorch checkpoints / Vivado project files are not included.**

## Network structure (implemented in hardware)

```
Input 28×28
  → Conv1 → ReLU → MaxPool 2×2
  → Conv2 → ReLU → MaxPool 2×2
  → FC1   → ReLU
  → FC2   → argmax → class 0..9
```

| Item | Where defined |
|------|----------------|
| Layer FSM states | `hardware_sim/rtl/hsc_cnn_top.v`, `cnn_constants.vh` |
| Conv / FC scheduling | `Conv_Engine_Ctrl.v`, `FC_Engine_Ctrl.v` |
| Parallel MAC (32 PE) | `Parallel_Mult_32.v`, `HSC_Encoder.v`, `PE.v`, `MAC_RELU.v` |
| ROM addressing / shifts | `cnn_constants.vh` |
| Biases | `Bias_LUT.v` |

Module-level dataflow: [docs/HARDWARE_MODULE_REFERENCE.txt](docs/HARDWARE_MODULE_REFERENCE.txt)

## Reference results (local build, not in repo)

| Metric | Value |
|--------|-------|
| MNIST test (XSim, 1000 samples) | 98.3% |
| Clock / WNS | 100 MHz / +1.758 ns |
| LUT / BRAM / DSP | 2972 / 59.5 / 4 |

## Repository layout

```
hardware_sim/
  rtl/           All synthesizable Verilog
  sim/           Behavioral weight ROM (simulation only)
  sim_tb/        Testbench + sample test_img.mem
  constraints/   timing.xdc
  weights/       Placeholder — weight files not shipped
docs/            Module reference (UTF-8)
```

## What is *not* in this repo

- Weight COE/MEM, `.pkl` models, export scripts
- Full Vivado `.xpr` / generated IP trees
- Synthesis/implementation reports

To run simulation yourself, generate or obtain weight init files compatible with `blk_mem_gen_0_behavioral.v` (`weights_rom256.mem` in the simulation working directory). Details: `hardware_sim/weights/README.txt`.

## Synthesis target

- **Top:** `hsc_cnn_top`
- **Part:** `xc7z020clg400-2`
- **Clock:** 100 MHz (`hardware_sim/constraints/timing.xdc`)

## HSC multiply (naming)

**HSC_Encoder** + **16-cycle PE** implement a **randomized approximate int8 MAC** (few DSPs). This is not hyperdimensional computing (HDC); see module comments and `HSC_Encoder.v`.
