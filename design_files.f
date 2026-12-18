# Transformer_Block_Top synthesis sources, one path per line.
# Paths are relative to this file. Match your actual filenames and case.
# If multiple modules are in one file, list that file once.
# Remove any entry already pulled in by a Verilog include.
# If QKV_Requantization is inside Requantization.sv, remove its separate entry.
# If Attention_Residual_Top is inside Residual_Add_4x4.sv, remove its separate entry.
# Do not list testbench.sv or simulator flags.

QKV_Projection.v
Requantization.sv
QKV_Requantization.sv
AttentionScore.sv
Attention_Frontend.sv
Score_Scale.sv
Softmax_Matrix.sv
Attention_Weights_top.sv
Attention_Context.sv
Single_Head_Attention_Top.sv
Output_Projection_4x4.sv
Attention_Output_Top.sv
Residual_Add_4x4.sv
Integer_Sqrt_64.sv
LayerNorm_Row_4.sv
LayerNorm_Matrix_4x4.sv
Attention_Norm_Top.sv
FFN_Linear_4x4.sv
Feed_Forward_4x4.sv
Transformer_Block_Top.sv
LayerNorm_Divider.sv
Softmax_Row_4.sv
Softmax_Weight_Divider.sv
