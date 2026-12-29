// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The opcodes this writer emits, named as the specification names them.
pub let op_nop : Word = 0

///|
pub let op_name : Word = 5

///|
pub let op_member_name : Word = 6

///|
pub let op_ext_inst_import : Word = 11

///|
pub let op_ext_inst : Word = 12

///|
pub let op_memory_model : Word = 14

///|
pub let op_entry_point : Word = 15

///|
pub let op_execution_mode : Word = 16

///|
pub let op_capability : Word = 17

///|
pub let op_type_void : Word = 19

///|
pub let op_type_bool : Word = 20

///|
pub let op_type_int : Word = 21

///|
pub let op_type_float : Word = 22

///|
pub let op_type_vector : Word = 23

///|
pub let op_type_matrix : Word = 24

///|
pub let op_type_image : Word = 25

///|
pub let op_type_sampler : Word = 26

///|
pub let op_type_sampled_image : Word = 27

///|
pub let op_type_array : Word = 28

///|
pub let op_type_runtime_array : Word = 29

///|
pub let op_type_struct : Word = 30

///|
pub let op_type_pointer : Word = 32

///|
pub let op_type_function : Word = 33

///|
pub let op_constant_true : Word = 41

///|
pub let op_constant_false : Word = 42

///|
pub let op_constant : Word = 43

///|
pub let op_constant_composite : Word = 44

///|
pub let op_constant_null : Word = 46

///|
pub let op_function : Word = 54

///|
pub let op_function_parameter : Word = 55

///|
pub let op_function_end : Word = 56

///|
pub let op_function_call : Word = 57

///|
pub let op_variable : Word = 59

///|
pub let op_load : Word = 61

///|
pub let op_store : Word = 62

///|
pub let op_access_chain : Word = 65

///|
pub let op_in_bounds_access_chain : Word = 66

///|
pub let op_decorate : Word = 71

///|
pub let op_member_decorate : Word = 72

///|
pub let op_vector_extract_dynamic : Word = 77

///|
pub let op_vector_shuffle : Word = 79

///|
pub let op_composite_construct : Word = 80

///|
pub let op_composite_extract : Word = 81

///|
pub let op_sampled_image : Word = 86

///|
pub let op_image_sample_implicit_lod : Word = 87

///|
pub let op_image_fetch : Word = 95

///|
pub let op_image_query_size_lod : Word = 103

///|
pub let op_convert_f_to_u : Word = 109

///|
pub let op_convert_f_to_s : Word = 110

///|
pub let op_convert_s_to_f : Word = 111

///|
pub let op_convert_u_to_f : Word = 113

///|
pub let op_bitcast : Word = 124

///|
pub let op_s_negate : Word = 126

///|
pub let op_f_negate : Word = 127

///|
pub let op_i_add : Word = 128

///|
pub let op_f_add : Word = 129

///|
pub let op_i_sub : Word = 130

///|
pub let op_f_sub : Word = 131

///|
pub let op_i_mul : Word = 132

///|
pub let op_f_mul : Word = 133

///|
pub let op_u_div : Word = 134

///|
pub let op_s_div : Word = 135

///|
pub let op_f_div : Word = 136

///|
pub let op_u_mod : Word = 137

///|
pub let op_s_rem : Word = 138

///|
pub let op_f_rem : Word = 139

///|
pub let op_f_mod : Word = 141

///|
pub let op_vector_times_scalar : Word = 142

///|
pub let op_matrix_times_vector : Word = 143

///|
pub let op_vector_times_matrix : Word = 144

///|
pub let op_matrix_times_matrix : Word = 146

///|
pub let op_any : Word = 154

///|
pub let op_all : Word = 155

///|
pub let op_logical_and : Word = 166

///|
pub let op_logical_or : Word = 167

///|
pub let op_logical_not : Word = 168

///|
pub let op_select : Word = 169

///|
pub let op_i_equal : Word = 170

///|
pub let op_i_not_equal : Word = 171

///|
pub let op_u_greater_than : Word = 172

///|
pub let op_s_greater_than : Word = 173

///|
pub let op_u_less_than : Word = 177

///|
pub let op_s_less_than : Word = 178

///|
pub let op_f_ord_equal : Word = 180

///|
pub let op_f_ord_not_equal : Word = 182

///|
pub let op_f_ord_less_than : Word = 184

///|
pub let op_f_ord_greater_than : Word = 186

///|
pub let op_f_ord_less_than_equal : Word = 188

///|
pub let op_u_greater_than_equal : Word = 190

///|
pub let op_s_greater_than_equal : Word = 191

///|
pub let op_f_ord_greater_than_equal : Word = 192

///|
pub let op_u_less_than_equal : Word = 194

///|
pub let op_s_less_than_equal : Word = 195

///|
pub let op_shift_left_logical : Word = 196

///|
pub let op_shift_right_logical : Word = 197

///|
pub let op_shift_right_arithmetic : Word = 198

///|
pub let op_bitwise_and : Word = 199

///|
pub let op_not : Word = 200

///|
pub let op_bitwise_or : Word = 197

///|
pub let op_bitwise_xor : Word = 202

///|
pub let op_bit_count : Word = 205

///|
pub let op_control_barrier : Word = 224

///|
pub let op_memory_barrier : Word = 225

///|
pub let op_phi : Word = 245

///|
pub let op_loop_merge : Word = 246

///|
pub let op_selection_merge : Word = 247

///|
pub let op_label : Word = 248

///|
pub let op_branch : Word = 249

///|
pub let op_branch_conditional : Word = 250

///|
pub let op_switch : Word = 251

///|
pub let op_kill : Word = 252

///|
pub let op_return : Word = 253

///|
pub let op_return_value : Word = 254

///|
pub let op_type_cooperative_matrix_khr : Word = 4456
