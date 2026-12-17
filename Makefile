sim:
	iverilog -g2012 -o /tmp/apb.vvp rtl/*.v tb/tb_apb.v && vvp /tmp/apb.vvp
uvm:
	@echo 'Questa: vlog rtl/*.v tb_uvm/apb_uvm_pkg.sv tb_uvm/tb_top.sv && vsim -c tb_top -do "run -all"'
