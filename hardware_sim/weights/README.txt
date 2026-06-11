Weight initialization files are NOT included in this repository.

The CNN topology and controller addressing are fixed in RTL (see cnn_constants.vh and
Conv_Engine_Ctrl / FC_Engine_Ctrl). Weights must match that layout if you run simulation
or synthesis.

For XSim with sim/blk_mem_gen_0_behavioral.v, place weights_rom256.mem in the simulation
working directory (see sim_tb flow). For Vivado BRAM IP, use a compatible .coe init file.

Generate weights with your own quantized-model export flow; software scripts are intentionally
omitted from this repo.
