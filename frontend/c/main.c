#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// MoonMIR prefixes AArch64 function symbols with '_' on this target.
#if defined(__aarch64__)
extern int fib(int) __asm__("_fib");
extern int classify(int, int) __asm__("_classify");
extern int bool_match(int) __asm__("_bool_match");
extern int bool_same(int, int) __asm__("_bool_same");
extern int arithmetic(int, int) __asm__("_arithmetic");
extern int negate(int) __asm__("_negate");
extern int compare(int, int) __asm__("_compare");
extern int different_only(int, int) __asm__("_different_only");
extern int is_positive(int) __asm__("_is_positive");
extern int maybe_bump(int, int) __asm__("_maybe_bump");
extern void echo_unit(int) __asm__("_echo_unit");
extern int unit_arg(void *, int) __asm__("_unit_arg");
extern int sum_to(int) __asm__("_sum_to");
extern int sum_range(int) __asm__("_sum_range");
extern int count_down(int) __asm__("_count_down");
extern int short_circuit_probe(int) __asm__("_short_circuit_probe");
extern int recursive_rhs(int) __asm__("_recursive_rhs");
extern int range_sum(int) __asm__("_range_sum");
extern int range_sum_inclusive(int) __asm__("_range_sum_inclusive");
extern int range_count(int) __asm__("_range_count");
extern int capped_sum(int) __asm__("_capped_sum");
extern int outer_break(int) __asm__("_outer_break");
extern int outer_continue(int) __asm__("_outer_continue");
extern int range_down(int) __asm__("_range_down");
extern int range_down_exclusive(int) __asm__("_range_down_exclusive");
extern int unary_plus(int) __asm__("_unary_plus");
extern int array_literal_sum(void) __asm__("_array_literal_sum");
extern int array_index_assign(int) __asm__("_array_index_assign");
extern int array_length(int32_t *) __asm__("_array_length");
extern int array_for_in_sum(int32_t *) __asm__("_array_for_in_sum");
extern int array_make_and_sum(int) __asm__("_array_make_and_sum");
extern int string_length(uint16_t *) __asm__("_string_length");
extern int string_concat_length(uint16_t *, uint16_t *)
    __asm__("_string_concat_length");
extern int string_literal_length(void) __asm__("_string_literal_length");
extern int identity_int(void) __asm__("_identity_int");
extern int identity_bool(void) __asm__("_identity_bool");
extern int first_int(void) __asm__("_first_int");
extern int first_bool(void) __asm__("_first_bool");
extern int pair_head_int(void) __asm__("_pair_head_int");
extern int pair_head_bool(void) __asm__("_pair_head_bool");
extern int first_of_or(int32_t *, int) __asm__("_first_of_or");
extern int adder_result(void) __asm__("_adder_result");
extern int adder_twice(int, int) __asm__("_adder_twice");
extern int apply_twice_literal(int) __asm__("_apply_twice_literal");
extern int apply_twice_adder(void) __asm__("_apply_twice_adder");
extern int mutable_counter(void) __asm__("_mutable_counter");
extern int counter_with_param(int) __asm__("_counter_with_param");
extern int curried(void) __asm__("_curried");
extern int ask_once(void) __asm__("_ask_once");
extern int ask_twice(void) __asm__("_ask_twice");
extern int ask_fallback(void) __asm__("_ask_fallback");
extern int ask_nested(void) __asm__("_ask_nested");
extern int ask_multi_dispatch(void) __asm__("_ask_multi_dispatch");
extern int ask_two_clauses(void) __asm__("_ask_two_clauses");
extern int ask_early_return(void) __asm__("_ask_early_return");
extern int ask_break(void) __asm__("_ask_break");
extern int ask_continue(void) __asm__("_ask_continue");
extern int fn_array_apply(void) __asm__("_fn_array_apply");
extern int fn_array_for_in(void) __asm__("_fn_array_for_in");
extern int fn_array_push(void) __asm__("_fn_array_push");
extern int string_array_total_length(void) __asm__("_string_array_total_length");
extern int nested_array_sum(void) __asm__("_nested_array_sum");
extern int deep_array_sum(void) __asm__("_deep_array_sum");
extern int string_array_first_length(uint16_t **) __asm__("_string_array_first_length");
extern int string_array_replace_first(void) __asm__("_string_array_replace_first");
extern int string_concat_drop(void) __asm__("_string_concat_drop");
extern int make_string_array_drop(void) __asm__("_make_string_array_drop");
extern int nested_drop(void) __asm__("_nested_drop");
extern int return_and_drop(void) __asm__("_return_and_drop");
extern int int_to_string_len(int) __asm__("_int_to_string_len");
extern int int_to_string_value(int) __asm__("_int_to_string_value");
extern int bool_to_string_len(int) __asm__("_bool_to_string_len");
extern int string_to_string_len(uint16_t *) __asm__("_string_to_string_len");
extern int parse_int_value(uint16_t *) __asm__("_parse_int_value");
extern int parse_int_negative(uint16_t *) __asm__("_parse_int_negative");
extern int push_int(void) __asm__("_push_int");
extern int push_bool(void) __asm__("_push_bool");
extern int push_string(void) __asm__("_push_string");
extern int append_int(void) __asm__("_append_int");
extern int append_bool(void) __asm__("_append_bool");
extern int append_string(void) __asm__("_append_string");
extern int map_int_sum(void) __asm__("_map_int_sum");
extern int map_int_to_string(void) __asm__("_map_int_to_string");
extern int filter_even_length(void) __asm__("_filter_even_length");
extern int filter_string_length(void) __asm__("_filter_string_length");
extern int println_int(void) __asm__("_println_int");
extern int println_string(void) __asm__("_println_string");
extern int println_bool(void) __asm__("_println_bool");
extern int print_int(void) __asm__("_print_int");
extern int println_array_int(void) __asm__("_println_array_int");
extern int println_array_string(void) __asm__("_println_array_string");
extern int println_array_nested(void) __asm__("_println_array_nested");
extern int println_bytes(void) __asm__("_println_bytes");
extern int print_array_bool(void) __asm__("_print_array_bool");
extern int array_int_to_string_len(void) __asm__("_array_int_to_string_len");
extern int array_empty_to_string_len(void) __asm__("_array_empty_to_string_len");
extern int array_string_to_string_len(void) __asm__("_array_string_to_string_len");
extern int array_nested_to_string_len(void) __asm__("_array_nested_to_string_len");
extern int array_float_to_string_len(void) __asm__("_array_float_to_string_len");
extern int array_char_to_string_len(void) __asm__("_array_char_to_string_len");
extern int fixed_array_to_string_len(void) __asm__("_fixed_array_to_string_len");
extern int bytes_to_string_len(void) __asm__("_bytes_to_string_len");
extern int bytes_escape_to_string_len(void) __asm__("_bytes_escape_to_string_len");
extern int bytes_quote_to_string_len(void) __asm__("_bytes_quote_to_string_len");
extern int point_sum(void) __asm__("_point_sum");
extern int point_move(void) __asm__("_point_move");
extern int point_make_and_sum(void) __asm__("_point_make_and_sum");
extern int shape_make_circle(void) __asm__("_shape_make_circle");
extern int shape_make_square(void) __asm__("_shape_make_square");
extern int shape_make_dot(void) __asm__("_shape_make_dot");
extern int greet_point(void) __asm__("_greet_point");
extern int greet_point_extra(void) __asm__("_greet_point_extra");
extern int greet_shape(void) __asm__("_greet_shape");
extern int greet_shape_extra(void) __asm__("_greet_shape_extra");
extern int labeled_label_len(void) __asm__("_labeled_label_len");
extern int labeled_replace_label(void) __asm__("_labeled_replace_label");
extern int labeled_tag_len(void) __asm__("_labeled_tag_len");
extern int vec_array_sum(void) __asm__("_vec_array_sum");
extern int vec_array_second(void) __asm__("_vec_array_second");
extern int vec_array_replace(void) __asm__("_vec_array_replace");
extern int vec_push(void) __asm__("_vec_push");
extern int msg_array_sum(void) __asm__("_msg_array_sum");
extern int msg_array_first(void) __asm__("_msg_array_first");
extern int vec_sized_int(void) __asm__("_vec_sized_int");
extern int vec_sized_bool(void) __asm__("_vec_sized_bool");
extern int greet_point_constrained(void) __asm__("_greet_point_constrained");
extern int greet_shape_constrained(void) __asm__("_greet_shape_constrained");
extern int cycle_self(void) __asm__("_cycle_self");
extern int cycle_two(void) __asm__("_cycle_two");
extern int cycle_chain(void) __asm__("_cycle_chain");
extern int cycle_array_ring(void) __asm__("_cycle_array_ring");
extern int discard_closures(void) __asm__("_discard_closures");
extern int discard_greeters(void) __asm__("_discard_greeters");
extern int discard_nested_closures(void) __asm__("_discard_nested_closures");
extern int handler_apply(void) __asm__("_handler_apply");
extern int handler_make_and_call(void) __asm__("_handler_make_and_call");
extern int op_make(void) __asm__("_op_make");
extern int empty_ints(void) __asm__("_empty_ints");
extern int empty_strings(void) __asm__("_empty_strings");
extern int box_int_value(void) __asm__("_box_int_value");
extern int box_string_len(void) __asm__("_box_string_len");
extern int box_of_ints(void) __asm__("_box_of_ints");
extern int box_of_point(void) __asm__("_box_of_point");
extern int box_replace_value(void) __asm__("_box_replace_value");
extern int box_wrap_value(void) __asm__("_box_wrap_value");
extern int wrapper_of_string(void) __asm__("_wrapper_of_string");
extern int wrapper_of_ints(void) __asm__("_wrapper_of_ints");
extern int wrapper_of_box(void) __asm__("_wrapper_of_box");
extern int box_of_wrapper(void) __asm__("_box_of_wrapper");
extern int box_array_sum(void) __asm__("_box_array_sum");
extern int option_some_int(void) __asm__("_option_some_int");
extern int option_none_int(void) __asm__("_option_none_int");
extern int option_some_string(void) __asm__("_option_some_string");
extern int option_none_string(void) __asm__("_option_none_string");
extern int option_some_arr(void) __asm__("_option_some_arr");
extern int option_none_arr(void) __asm__("_option_none_arr");
extern int option_find_some(void) __asm__("_option_find_some");
extern int option_find_none(void) __asm__("_option_find_none");
extern int option_nested_some(void) __asm__("_option_nested_some");
extern int option_nested_inner_none(void) __asm__("_option_nested_inner_none");
extern int option_nested_outer_none(void) __asm__("_option_nested_outer_none");
extern int option_holder_value(void) __asm__("_option_holder_value");
extern int option_array_some(void) __asm__("_option_array_some");
extern int option_array_none(void) __asm__("_option_array_none");
extern int array_get_first(int32_t *) __asm__("_array_get_first");
extern int array_get_last(int32_t *) __asm__("_array_get_last");
extern int array_get_oob(void) __asm__("_array_get_oob");
extern int array_get_negative(void) __asm__("_array_get_negative");
extern int array_get_string_len(void) __asm__("_array_get_string_len");
extern int array_get_string_oob(void) __asm__("_array_get_string_oob");
extern int array_get_bool(void) __asm__("_array_get_bool");
extern int array_set_int(void) __asm__("_array_set_int");
extern int array_set_string(void) __asm__("_array_set_string");
extern int array_set_bool(void) __asm__("_array_set_bool");
extern int array_set_preserves(void) __asm__("_array_set_preserves");
extern int array_contains_int(void) __asm__("_array_contains_int");
extern int array_contains_int_missing(void) __asm__("_array_contains_int_missing");
extern int array_contains_empty(void) __asm__("_array_contains_empty");
extern int array_contains_string(void) __asm__("_array_contains_string");
extern int array_contains_string_missing(void) __asm__("_array_contains_string_missing");
extern int array_contains_bool(void) __asm__("_array_contains_bool");
extern int array_slice_middle(void) __asm__("_array_slice_middle");
extern int array_slice_to_end(void) __asm__("_array_slice_to_end");
extern int array_slice_empty(void) __asm__("_array_slice_empty");
extern int array_slice_first(void) __asm__("_array_slice_first");
extern int array_slice_string(void) __asm__("_array_slice_string");
extern int array_view_middle(void) __asm__("_array_view_middle");
extern int array_view_length(void) __asm__("_array_view_length");
extern int array_view_to_end(void) __asm__("_array_view_to_end");
extern int array_view_from_start(void) __asm__("_array_view_from_start");
extern int array_view_empty(void) __asm__("_array_view_empty");
extern int array_view_get(void) __asm__("_array_view_get");
extern int array_view_contains(void) __asm__("_array_view_contains");
extern int array_view_sees_mutation(void) __asm__("_array_view_sees_mutation");
extern int array_view_of_view(void) __asm__("_array_view_of_view");
extern int array_view_string(void) __asm__("_array_view_string");
extern int array_view_keeps_backing_alive(void) __asm__("_array_view_keeps_backing_alive");
extern int array_view_bool(void) __asm__("_array_view_bool");
extern int mut_array_view_set(void) __asm__("_mut_array_view_set");
extern int mut_array_view_index(void) __asm__("_mut_array_view_index");
extern int mut_array_view_boundaries(void) __asm__("_mut_array_view_boundaries");
extern int mut_array_view_read_back(void) __asm__("_mut_array_view_read_back");
extern int mut_array_view_of_view(void) __asm__("_mut_array_view_of_view");
extern int mut_array_view_exact_view(void) __asm__("_mut_array_view_exact_view");
extern int mut_array_view_length(void) __asm__("_mut_array_view_length");
extern int mut_array_view_get(void) __asm__("_mut_array_view_get");
extern int mut_array_view_get_none(void) __asm__("_mut_array_view_get_none");
extern int mut_array_view_contains(void) __asm__("_mut_array_view_contains");
extern int string_contains_sub(void) __asm__("_string_contains_sub");
extern int string_contains_missing(void) __asm__("_string_contains_missing");
extern int string_contains_empty_needle(void) __asm__("_string_contains_empty_needle");
extern int string_contains_longer_needle(void) __asm__("_string_contains_longer_needle");
extern int string_contains_empty(void) __asm__("_string_contains_empty");
extern int string_substring_middle(void) __asm__("_string_substring_middle");
extern int string_substring_to_end(void) __asm__("_string_substring_to_end");
extern int string_substring_empty(void) __asm__("_string_substring_empty");
extern int string_substring_first(void) __asm__("_string_substring_first");
extern int string_substring_full(void) __asm__("_string_substring_full");
extern int string_find_world(void) __asm__("_string_find_world");
extern int string_find_missing(void) __asm__("_string_find_missing");
extern int string_find_empty_needle(void) __asm__("_string_find_empty_needle");
extern int string_find_longer_needle(void) __asm__("_string_find_longer_needle");
extern int string_find_empty(void) __asm__("_string_find_empty");
extern int string_find_first(void) __asm__("_string_find_first");
extern int string_index_of_alias(void) __asm__("_string_index_of_alias");
extern int string_split_length(void) __asm__("_string_split_length");
extern int string_split_first_len(void) __asm__("_string_split_first_len");
extern int string_split_second_len(void) __asm__("_string_split_second_len");
extern int string_split_last_len(void) __asm__("_string_split_last_len");
extern int string_split_missing(void) __asm__("_string_split_missing");
extern int string_split_missing_first_len(void) __asm__("_string_split_missing_first_len");
extern int string_split_consecutive(void) __asm__("_string_split_consecutive");
extern int string_split_consecutive_empty(void) __asm__("_string_split_consecutive_empty");
extern int string_split_leading(void) __asm__("_string_split_leading");
extern int string_split_trailing(void) __asm__("_string_split_trailing");
extern int string_split_multi_sep(void) __asm__("_string_split_multi_sep");
extern int string_split_multi_sep_piece(void) __asm__("_string_split_multi_sep_piece");
extern int string_split_empty_sep(void) __asm__("_string_split_empty_sep");
extern int string_split_empty_sep_first(void) __asm__("_string_split_empty_sep_first");
extern int string_split_empty_sep_second(void) __asm__("_string_split_empty_sep_second");
extern int string_split_empty_string(void) __asm__("_string_split_empty_string");
extern int string_split_empty_no_sep(void) __asm__("_string_split_empty_no_sep");
extern int string_split_empty_no_sep_first(void) __asm__("_string_split_empty_no_sep_first");
extern int string_split_astral_piece(void) __asm__("_string_split_astral_piece");
extern int string_trim_default(void) __asm__("_string_trim_default");
extern int string_trim_whitespace(void) __asm__("_string_trim_whitespace");
extern int string_trim_chars(void) __asm__("_string_trim_chars");
extern int string_trim_all(void) __asm__("_string_trim_all");
extern int string_trim_empty(void) __asm__("_string_trim_empty");
extern int string_trim_noop(void) __asm__("_string_trim_noop");
extern int string_trim_mixed(void) __asm__("_string_trim_mixed");
extern int string_trim_interior(void) __asm__("_string_trim_interior");
extern int string_trim_chars_empty(void) __asm__("_string_trim_chars_empty");
extern int string_to_lower_len(void) __asm__("_string_to_lower_len");
extern int string_to_lower_contains(void) __asm__("_string_to_lower_contains");
extern int string_to_lower_mixed(void) __asm__("_string_to_lower_mixed");
extern int string_to_lower_noop(void) __asm__("_string_to_lower_noop");
extern int string_to_lower_astral(void) __asm__("_string_to_lower_astral");
extern int string_to_lower_astral_len(void) __asm__("_string_to_lower_astral_len");
extern int string_to_lower_empty(void) __asm__("_string_to_lower_empty");
extern int string_to_upper_len(void) __asm__("_string_to_upper_len");
extern int string_to_upper_contains(void) __asm__("_string_to_upper_contains");
extern int string_to_upper_mixed(void) __asm__("_string_to_upper_mixed");
extern int string_to_upper_noop(void) __asm__("_string_to_upper_noop");
extern int string_to_upper_astral(void) __asm__("_string_to_upper_astral");
extern int string_to_upper_astral_len(void) __asm__("_string_to_upper_astral_len");
extern int string_to_upper_empty(void) __asm__("_string_to_upper_empty");
extern int64_t i64_wrap_add(void) __asm__("_i64_wrap_add");
extern int64_t i64_wrap_mul(void) __asm__("_i64_wrap_mul");
extern int64_t i64_div_trunc(void) __asm__("_i64_div_trunc");
extern int64_t i64_rem_sign(void) __asm__("_i64_rem_sign");
extern int64_t i64_shl_mask(void) __asm__("_i64_shl_mask");
extern int64_t i64_shr_arith(void) __asm__("_i64_shr_arith");
extern int64_t i64_neg_min(void) __asm__("_i64_neg_min");
extern int64_t i64_bitwise(void) __asm__("_i64_bitwise");
extern int i64_match(void) __asm__("_i64_match");
extern int64_t i64_aug_add(void) __asm__("_i64_aug_add");
extern int64_t i64_array_sum(void) __asm__("_i64_array_sum");
extern int64_t i64_array_push(void) __asm__("_i64_array_push");
extern int i64_to_string_len(void) __asm__("_i64_to_string_len");
extern int64_t i64_parse_min(uint16_t *) __asm__("_i64_parse_min");
extern int parse_int_hex(uint16_t *) __asm__("_parse_int_hex");
extern int parse_int_underscore(uint16_t *) __asm__("_parse_int_underscore");
extern int64_t parse_int64_hex(uint16_t *) __asm__("_parse_int64_hex");
extern uint32_t parse_uint_hex(uint16_t *) __asm__("_parse_uint_hex");
extern uint64_t parse_uint64_hex(uint16_t *) __asm__("_parse_uint64_hex");
extern double double_parse_underscore(uint16_t *) __asm__("_double_parse_underscore");
extern uint32_t uint_wrap_add(void) __asm__("_uint_wrap_add");
extern uint32_t uint_wrap_sub(void) __asm__("_uint_wrap_sub");
extern uint32_t uint_div_high(void) __asm__("_uint_div_high");
extern uint32_t uint_rem_high(void) __asm__("_uint_rem_high");
extern int uint_cmp_high(void) __asm__("_uint_cmp_high");
extern uint32_t uint_shr_logical(void) __asm__("_uint_shr_logical");
extern uint32_t uint_shl_mask(void) __asm__("_uint_shl_mask");
extern uint32_t uint_neg(void) __asm__("_uint_neg");
extern int uint_to_string_len(void) __asm__("_uint_to_string_len");
extern uint32_t uint_parse_max(uint16_t *) __asm__("_uint_parse_max");
extern uint32_t uint32_alias_add(uint32_t, uint32_t)
    __asm__("_uint32_alias_add");
extern uint64_t uint64_wrap_add(void) __asm__("_uint64_wrap_add");
extern uint64_t uint64_div_high(void) __asm__("_uint64_div_high");
extern uint64_t uint64_rem_high(void) __asm__("_uint64_rem_high");
extern uint64_t uint64_shr_logical(void) __asm__("_uint64_shr_logical");
extern uint64_t uint64_shl_mask(void) __asm__("_uint64_shl_mask");
extern int uint64_cmp_high(void) __asm__("_uint64_cmp_high");
extern int uint64_to_string_len(void) __asm__("_uint64_to_string_len");
extern uint64_t uint64_parse_max(uint16_t *) __asm__("_uint64_parse_max");
extern int int16_wrap_add(void) __asm__("_int16_wrap_add");
extern int int16_wrap_mul(void) __asm__("_int16_wrap_mul");
extern int int16_lit_trunc(void) __asm__("_int16_lit_trunc");
extern int int16_div(void) __asm__("_int16_div");
extern int int16_shr_arith(void) __asm__("_int16_shr_arith");
extern int int16_to_string_len(void) __asm__("_int16_to_string_len");
extern int uint16_wrap_add(void) __asm__("_uint16_wrap_add");
extern int uint16_wrap_sub(void) __asm__("_uint16_wrap_sub");
extern int uint16_lit_trunc(void) __asm__("_uint16_lit_trunc");
extern int uint16_shr_logical(void) __asm__("_uint16_shr_logical");
extern int uint16_cmp(void) __asm__("_uint16_cmp");
extern int64_t big_counter_add(void) __asm__("_big_counter_add");
extern uint32_t big_counter_count(void) __asm__("_big_counter_count");
extern int int32_alias(int, int) __asm__("_int32_alias");
extern float float_add(float, float) __asm__("_float_add");
extern float float_ops(float, float, float, float, float) __asm__("_float_ops");
extern float float_rem(float, float) __asm__("_float_rem");
extern int float_cmp(float, float) __asm__("_float_cmp");
extern float float_neg(float) __asm__("_float_neg");
extern float float_const(void) __asm__("_float_const");
extern float float_aug(void) __asm__("_float_aug");
extern int float_to_string_len(float) __asm__("_float_to_string_len");
extern double double_add(double, double) __asm__("_double_add");
extern double double_ops(double, double, double, double, double)
    __asm__("_double_ops");
extern double double_rem(double, double) __asm__("_double_rem");
extern int double_cmp(double, double) __asm__("_double_cmp");
extern double double_neg(double) __asm__("_double_neg");
extern double double_const(void) __asm__("_double_const");
extern double double_aug(void) __asm__("_double_aug");
extern int double_to_string_len(double) __asm__("_double_to_string_len");
extern float float_array_sum(void) __asm__("_float_array_sum");
extern double double_array_push_sum(void) __asm__("_double_array_push_sum");
extern double double_parse(uint16_t *) __asm__("_double_parse");
extern int byte_wrap_add(void) __asm__("_byte_wrap_add");
extern int byte_wrap_mul(void) __asm__("_byte_wrap_mul");
extern int byte_wrap_sub(void) __asm__("_byte_wrap_sub");
extern int byte_div(void) __asm__("_byte_div");
extern int byte_rem(void) __asm__("_byte_rem");
extern int byte_shl_trunc(void) __asm__("_byte_shl_trunc");
extern int byte_shr_logical(void) __asm__("_byte_shr_logical");
extern int byte_bitwise(void) __asm__("_byte_bitwise");
extern int byte_cmp(void) __asm__("_byte_cmp");
extern int byte_conv(void) __asm__("_byte_conv");
extern int byte_lit_trunc(void) __asm__("_byte_lit_trunc");
extern int byte_char(void) __asm__("_byte_char");
extern int byte_to_string_len(void) __asm__("_byte_to_string_len");
extern int byte_array_sum(void) __asm__("_byte_array_sum");
extern int byte_array_push(void) __asm__("_byte_array_push");
extern int byte_array_push_sum(void) __asm__("_byte_array_push_sum");
extern int byte_array_append(void) __asm__("_byte_array_append");
extern int byte_match(void) __asm__("_byte_match");
extern int int_lnot(void) __asm__("_int_lnot");
extern int int_lnot_var(int) __asm__("_int_lnot_var");
extern uint32_t uint_lnot(void) __asm__("_uint_lnot");
extern int64_t int64_lnot(void) __asm__("_int64_lnot");
extern uint64_t uint64_lnot(void) __asm__("_uint64_lnot");
extern int int16_lnot(void) __asm__("_int16_lnot");
extern int uint16_lnot(void) __asm__("_uint16_lnot");
extern int byte_lnot(void) __asm__("_byte_lnot");
extern int int_shl_mask(void) __asm__("_int_shl_mask");
extern int int_shr_arith(void) __asm__("_int_shr_arith");
extern uint32_t uint_shr_mask(void) __asm__("_uint_shr_mask");
extern int int_bitwise(void) __asm__("_int_bitwise");
extern int string_cmp_shortlex(void) __asm__("_string_cmp_shortlex");
extern int string_cmp_prefix(void) __asm__("_string_cmp_prefix");
extern int string_cmp_empty(void) __asm__("_string_cmp_empty");
extern int string_cmp_unicode(void) __asm__("_string_cmp_unicode");
extern int string_cmp_params(uint16_t *, uint16_t *)
    __asm__("_string_cmp_params");
extern int string_concat_empty(void) __asm__("_string_concat_empty");
extern int string_concat_params(uint16_t *, uint16_t *)
    __asm__("_string_concat_params");
extern int string_eq_unicode(void) __asm__("_string_eq_unicode");
extern int chain_nested(void) __asm__("_chain_nested");
extern int hashmap_int_get_hit(void) __asm__("_hashmap_int_get_hit");
extern int hashmap_int_get_miss(void) __asm__("_hashmap_int_get_miss");
extern int hashmap_int_upsert(void) __asm__("_hashmap_int_upsert");
extern int hashmap_int_upsert_value(void)
    __asm__("_hashmap_int_upsert_value");
extern int hashmap_int_length(void) __asm__("_hashmap_int_length");
extern int hashmap_int_remove(void) __asm__("_hashmap_int_remove");
extern int hashmap_int_remove_then_get(void)
    __asm__("_hashmap_int_remove_then_get");
extern int hashmap_int_contains(void) __asm__("_hashmap_int_contains");
extern int hashmap_string_get(void) __asm__("_hashmap_string_get");
extern int hashmap_string_get_miss(void) __asm__("_hashmap_string_get_miss");
extern int hashmap_string_value(void) __asm__("_hashmap_string_value");
extern int hashmap_string_remove(void) __asm__("_hashmap_string_remove");
extern int hashmap_seeded(void) __asm__("_hashmap_seeded");
extern int hashset_int_dedup(void) __asm__("_hashset_int_dedup");
extern int hashset_int_contains(void) __asm__("_hashset_int_contains");
extern int hashset_int_remove(void) __asm__("_hashset_int_remove");
extern int hashset_int_to_array(void) __asm__("_hashset_int_to_array");
extern int hashset_string(void) __asm__("_hashset_string");
extern int hashmap_clear_length(void) __asm__("_hashmap_clear_length");
extern int hashmap_clear_then_get(void) __asm__("_hashmap_clear_then_get");
extern int hashmap_is_empty(void) __asm__("_hashmap_is_empty");
extern int hashset_clear_is_empty(void) __asm__("_hashset_clear_is_empty");
extern int hashmap_get_or_default_hit(void)
    __asm__("_hashmap_get_or_default_hit");
extern int hashmap_get_or_default_miss(void)
    __asm__("_hashmap_get_or_default_miss");
extern int hashmap_update_insert(void) __asm__("_hashmap_update_insert");
extern int hashmap_update_existing(void) __asm__("_hashmap_update_existing");
extern int hashmap_update_remove(void) __asm__("_hashmap_update_remove");
extern int hashmap_remove_and_get(void) __asm__("_hashmap_remove_and_get");
extern int hashmap_remove_and_get_miss(void)
    __asm__("_hashmap_remove_and_get_miss");
extern int hashmap_copy_independent(void)
    __asm__("_hashmap_copy_independent");
extern int hashset_copy_independent(void)
    __asm__("_hashset_copy_independent");
extern int hashmap_keys_collect(void) __asm__("_hashmap_keys_collect");
extern int hashmap_values_collect(void) __asm__("_hashmap_values_collect");
extern int hashmap_iter_count(void) __asm__("_hashmap_iter_count");
extern int hashset_iter_count(void) __asm__("_hashset_iter_count");
extern int hashmap_iter_pairs_sum(void) __asm__("_hashmap_iter_pairs_sum");
extern int iter_map_collect(void) __asm__("_iter_map_collect");
extern int iter_filter_length(void) __asm__("_iter_filter_length");
extern int iter_range_collect(void) __asm__("_iter_range_collect");
extern int iter_chain_map_filter(void) __asm__("_iter_chain_map_filter");
extern int iter_range_inclusive_collect(void) __asm__("_iter_range_inclusive_collect");
extern int iter_range_reverse_collect(void) __asm__("_iter_range_reverse_collect");
extern int iter_empty_collect(void) __asm__("_iter_empty_collect");
extern int iter_take_collect(void) __asm__("_iter_take_collect");
extern int iter_take_over_length(void) __asm__("_iter_take_over_length");
extern int iter_take_zero(void) __asm__("_iter_take_zero");
extern int iter_drop_collect(void) __asm__("_iter_drop_collect");
extern int iter_drop_over_length(void) __asm__("_iter_drop_over_length");
extern int iter_drop_zero(void) __asm__("_iter_drop_zero");
extern int iter_zip_shorter(void) __asm__("_iter_zip_shorter");
extern int iter_zip_length(void) __asm__("_iter_zip_length");
extern int iter_zip_range_string(void) __asm__("_iter_zip_range_string");
extern int iter_concat_collect(void) __asm__("_iter_concat_collect");
extern int iter_concat_empty_first(void) __asm__("_iter_concat_empty_first");
extern int iter_concat_empty_second(void) __asm__("_iter_concat_empty_second");
extern int iter_find_first_hit(void) __asm__("_iter_find_first_hit");
extern int iter_find_first_miss(void) __asm__("_iter_find_first_miss");
extern int iter_any_true(void) __asm__("_iter_any_true");
extern int iter_any_false(void) __asm__("_iter_any_false");
extern int iter_any_short_circuit(void) __asm__("_iter_any_short_circuit");
extern int iter_all_true(void) __asm__("_iter_all_true");
extern int iter_all_short_circuit(void) __asm__("_iter_all_short_circuit");
extern int iter_fold_sum(void) __asm__("_iter_fold_sum");
extern int iter_fold_empty_init(void) __asm__("_iter_fold_empty_init");
extern int iter_fold_product(void) __asm__("_iter_fold_product");
extern int iter_fold_string_concat(void) __asm__("_iter_fold_string_concat");
extern int iter_take_map_chain(void) __asm__("_iter_take_map_chain");
extern int iter_drop_filter_chain(void) __asm__("_iter_drop_filter_chain");
extern int iter_zip_take_chain(void) __asm__("_iter_zip_take_chain");
extern int string_iter_ascii_collect(void) __asm__("_string_iter_ascii_collect");
extern int string_iter_count_multibyte(void) __asm__("_string_iter_count_multibyte");
extern int string_iter_emoji_count(void) __asm__("_string_iter_emoji_count");
extern int string_iter_emoji_codepoint(void) __asm__("_string_iter_emoji_codepoint");
extern int string_iter_multibyte_codepoints(void) __asm__("_string_iter_multibyte_codepoints");
extern int string_iter_filter(void) __asm__("_string_iter_filter");
extern int string_iter_map_ints(void) __asm__("_string_iter_map_ints");
extern int string_iter_take(void) __asm__("_string_iter_take");
extern int string_iter_drop(void) __asm__("_string_iter_drop");
extern int string_iter_fold(void) __asm__("_string_iter_fold");
extern int string_iter_find_first(void) __asm__("_string_iter_find_first");
extern int string_iter_empty(void) __asm__("_string_iter_empty");
extern int string_iter_let_mut(void) __asm__("_string_iter_let_mut");
extern int string_iter_concat(void) __asm__("_string_iter_concat");
extern int fixedarray_int_literal(void) __asm__("_fixedarray_int_literal");
extern int fixedarray_string_length(void) __asm__("_fixedarray_string_length");
extern int fixedarray_make(void) __asm__("_fixedarray_make");
extern int fixedarray_makei(void) __asm__("_fixedarray_makei");
extern int fixedarray_make_empty(void) __asm__("_fixedarray_make_empty");
extern int fixedarray_from_array(void) __asm__("_fixedarray_from_array");
extern int fixedarray_from_view(void) __asm__("_fixedarray_from_view");
extern int fixedarray_from_fixed_array(void) __asm__("_fixedarray_from_fixed_array");
extern int fixedarray_get(void) __asm__("_fixedarray_get");
extern int fixedarray_get_none(void) __asm__("_fixedarray_get_none");
extern int fixedarray_contains(void) __asm__("_fixedarray_contains");
extern int fixedarray_is_empty(void) __asm__("_fixedarray_is_empty");
extern int fixedarray_view(void) __asm__("_fixedarray_view");
extern int fixedarray_set(void) __asm__("_fixedarray_set");
extern int block_break_skip(void) __asm__("_block_break_skip");
extern int block_break_mut(void) __asm__("_block_break_mut");
extern int nested_block_break(void) __asm__("_nested_block_break");
extern int loop_block_break(int) __asm__("_loop_block_break");
extern int block_continue_loop(int) __asm__("_block_continue_loop");
extern int valued_block_two(int, int) __asm__("_valued_block_two");
extern int valued_block_mixed(int) __asm__("_valued_block_mixed");
extern int valued_block_string(int) __asm__("_valued_block_string");
extern int valued_block_array(int) __asm__("_valued_block_array");
extern int while_valued(int) __asm__("_while_valued");
extern int for_valued(int) __asm__("_for_valued");
extern int range_valued(int) __asm__("_range_valued");
extern int array_valued(int32_t *) __asm__("_array_valued");
extern int while_valued_string(int) __asm__("_while_valued_string");
extern int parse_int_or(uint16_t *, int) __asm__("_parse_int_or");
extern int parse_int_or_msg(uint16_t *, int) __asm__("_parse_int_or_msg");
extern int64_t parse_int64_or(uint16_t *) __asm__("_parse_int64_or");
extern uint32_t parse_uint_or(uint16_t *) __asm__("_parse_uint_or");
extern double parse_double_or(uint16_t *) __asm__("_parse_double_or");
extern int maybe_fail_or(int, int) __asm__("_maybe_fail_or");
extern int nested_parse(uint16_t *) __asm__("_nested_parse");
extern int loop_raise(int) __asm__("_loop_raise");
extern int try_break(int) __asm__("_try_break");
extern int try_return(int) __asm__("_try_return");
extern int grade(int) __asm__("_grade");
extern int rev_range(int) __asm__("_rev_range");
extern int oddish(int) __asm__("_oddish");
extern int or_range(int) __asm__("_or_range");
extern int range64(int64_t) __asm__("_range64");
extern int greet(uint16_t *) __asm__("_greet");
extern int bytes_lit_length(void) __asm__("_bytes_lit_length");
extern int bytes_lit_index(void) __asm__("_bytes_lit_index");
extern int bytes_make_length(void) __asm__("_bytes_make_length");
extern int bytes_make_index(void) __asm__("_bytes_make_index");
extern int bytes_make_negative(void) __asm__("_bytes_make_negative");
extern int bytes_concat_length(void) __asm__("_bytes_concat_length");
extern int bytes_concat_index(void) __asm__("_bytes_concat_index");
extern int bytes_from_array_length(void) __asm__("_bytes_from_array_length");
extern int bytes_from_array_index(void) __asm__("_bytes_from_array_index");
extern int bytes_to_array_length(void) __asm__("_bytes_to_array_length");
extern int bytes_to_array_index(void) __asm__("_bytes_to_array_index");
extern int string_to_bytes_length(void) __asm__("_string_to_bytes_length");
extern int string_to_bytes_index(void) __asm__("_string_to_bytes_index");
extern int bytes_get_some(void) __asm__("_bytes_get_some");
extern int bytes_get_none(void) __asm__("_bytes_get_none");
extern int bytes_lit_escape_index(void) __asm__("_bytes_lit_escape_index");
extern int bytes_is_empty_empty(void) __asm__("_bytes_is_empty_empty");
extern int bytes_is_empty_nonempty(void) __asm__("_bytes_is_empty_nonempty");
extern int bytes_makei_length(void) __asm__("_bytes_makei_length");
extern int bytes_makei_index(void) __asm__("_bytes_makei_index");
extern int bytes_makei_negative(void) __asm__("_bytes_makei_negative");
extern int bytes_get_view_length(void) __asm__("_bytes_get_view_length");
extern int bytes_get_view_index(void) __asm__("_bytes_get_view_index");
extern int bytes_get_view_none(void) __asm__("_bytes_get_view_none");
extern int bytes_get_view_is_empty(void) __asm__("_bytes_get_view_is_empty");
extern int bytes_subbytes_length(void) __asm__("_bytes_subbytes_length");
extern int bytes_subbytes_index(void) __asm__("_bytes_subbytes_index");
extern int bytes_subbytes_default_end(void) __asm__("_bytes_subbytes_default_end");
extern int bytes_subbytes_empty(void) __asm__("_bytes_subbytes_empty");
extern int bytes_set_readback(void) __asm__("_bytes_set_readback");
extern int bytes_set_keeps_other(void) __asm__("_bytes_set_keeps_other");
extern int char_ascii_code(void) __asm__("_char_ascii_code");
extern int char_eacute_code(void) __asm__("_char_eacute_code");
extern int char_cjk_code(void) __asm__("_char_cjk_code");
extern int char_astral_code(void) __asm__("_char_astral_code");
extern int char_escape_code(void) __asm__("_char_escape_code");
extern int char_hex_escape_code(void) __asm__("_char_hex_escape_code");
extern unsigned char_to_uint(void) __asm__("_char_to_uint");
extern int char_param_code(int) __asm__("_char_param_code");
extern int char_param_call(void) __asm__("_char_param_call");
extern int char_compare(void) __asm__("_char_compare");
extern int char_equality(void) __asm__("_char_equality");
extern int char_match(void) __asm__("_char_match");
extern int char_to_string_len_ascii(void) __asm__("_char_to_string_len_ascii");
extern int char_to_string_len_bmp(void) __asm__("_char_to_string_len_bmp");
extern int char_to_string_len_astral(void) __asm__("_char_to_string_len_astral");
extern int char_to_string_roundtrip(void) __asm__("_char_to_string_roundtrip");
extern int char_to_string_concat_len(void) __asm__("_char_to_string_concat_len");
extern int char_to_bytes_len(void) __asm__("_char_to_bytes_len");
extern int char_to_bytes_index(void) __asm__("_char_to_bytes_index");
extern int char_to_bytes_astral_len(void) __asm__("_char_to_bytes_astral_len");
extern int char_to_bytes_astral_first(void) __asm__("_char_to_bytes_astral_first");
extern int char_to_bytes_astral_second(void) __asm__("_char_to_bytes_astral_second");
extern int int_to_char_some(void) __asm__("_int_to_char_some");
extern int int_to_char_none(void) __asm__("_int_to_char_none");
extern int int_to_char_surrogate_none(void) __asm__("_int_to_char_surrogate_none");
extern int uint_to_char(void) __asm__("_uint_to_char");
extern int byte_to_char(void) __asm__("_byte_to_char");
extern int char_array_sum(void) __asm__("_char_array_sum");
extern int char_array_push(void) __asm__("_char_array_push");
extern int char_array_push_sum(void) __asm__("_char_array_push_sum");
extern int char_array_get_some(void) __asm__("_char_array_get_some");
extern int char_array_get_none(void) __asm__("_char_array_get_none");
extern int char_array_contains(void) __asm__("_char_array_contains");
extern int char_array_set(void) __asm__("_char_array_set");
extern int array_rev_empty(void) __asm__("_array_rev_empty");
extern int array_rev_single(void) __asm__("_array_rev_single");
extern int array_rev_multi(void) __asm__("_array_rev_multi");
extern int array_rev_keeps_source(void) __asm__("_array_rev_keeps_source");
extern int array_rev_string(void) __asm__("_array_rev_string");
extern int array_rev_in_place(void) __asm__("_array_rev_in_place");
extern int array_rev_in_place_empty(void) __asm__("_array_rev_in_place_empty");
extern int array_rev_in_place_single(void) __asm__("_array_rev_in_place_single");
extern int array_sort_sorted(void) __asm__("_array_sort_sorted");
extern int array_sort_descending(void) __asm__("_array_sort_descending");
extern int array_sort_duplicates(void) __asm__("_array_sort_duplicates");
extern int array_sort_float(void) __asm__("_array_sort_float");
extern int array_sort_double(void) __asm__("_array_sort_double");
extern int array_sort_uint(void) __asm__("_array_sort_uint");
extern int64_t array_sort_int64(void) __asm__("_array_sort_int64");
extern int array_sort_byte(void) __asm__("_array_sort_byte");
extern int array_contains_all_true(void) __asm__("_array_contains_all_true");
extern int array_contains_all_missing(void) __asm__("_array_contains_all_missing");
extern int array_contains_all_empty_needles(void) __asm__("_array_contains_all_empty_needles");
extern int array_contains_all_string(void) __asm__("_array_contains_all_string");
extern int array_contains_all_duplicate_needle(void) __asm__("_array_contains_all_duplicate_needle");
extern int array_concat_int(void) __asm__("_array_concat_int");
extern int array_concat_with_empty_left(void) __asm__("_array_concat_with_empty_left");
extern int array_concat_with_empty_right(void) __asm__("_array_concat_with_empty_right");
extern int array_concat_string(void) __asm__("_array_concat_string");
extern int array_concat_keeps_sources(void) __asm__("_array_concat_keeps_sources");
extern int array_copy_int(void) __asm__("_array_copy_int");
extern int array_copy_empty(void) __asm__("_array_copy_empty");
extern int array_copy_independent(void) __asm__("_array_copy_independent");
extern int array_copy_string(void) __asm__("_array_copy_string");
extern int tuple_make_sum(void) __asm__("_tuple_make_sum");
extern int tuple_field_mixed(void) __asm__("_tuple_field_mixed");
extern int tuple_destructure(void) __asm__("_tuple_destructure");
extern int tuple_nested_destructure(void) __asm__("_tuple_nested_destructure");
extern int tuple_param_and_return(void) __asm__("_tuple_param_and_return");
extern int tuple_nested_option_guard(void) __asm__("_tuple_nested_option_guard");
extern int tuple_guard_multi(void) __asm__("_tuple_guard_multi");
extern int tuple_nested_pattern(void) __asm__("_tuple_nested_pattern");
extern int tuple_array_pattern_rest(void) __asm__("_tuple_array_pattern_rest");
extern int tuple_array_pattern_tail(void) __asm__("_tuple_array_pattern_tail");
extern int tuple_array_pattern_fixed(void) __asm__("_tuple_array_pattern_fixed");
extern int tuple_array_pattern_mismatch(void) __asm__("_tuple_array_pattern_mismatch");
extern int tuple_in_struct(void) __asm__("_tuple_in_struct");
extern int tuple_in_enum(void) __asm__("_tuple_in_enum");
extern int tuple_of_tuples(void) __asm__("_tuple_of_tuples");

extern void mb_register_layouts(void) __asm__("_mb_register_layouts");
extern void mb_flush_cycles(void) __asm__("_mb_flush_cycles");
extern int64_t mb_live_count(void) __asm__("_mb_live_count");
#else
extern int fib(int);
extern int classify(int, int);
extern int bool_match(int);
extern int bool_same(int, int);
extern int arithmetic(int, int);
extern int negate(int);
extern int compare(int, int);
extern int different_only(int, int);
extern int is_positive(int);
extern int maybe_bump(int, int);
extern void echo_unit(int);
extern int unit_arg(void *, int);
extern int sum_to(int);
extern int sum_range(int);
extern int count_down(int);
extern int short_circuit_probe(int);
extern int recursive_rhs(int);
extern int range_sum(int);
extern int range_sum_inclusive(int);
extern int range_count(int);
extern int capped_sum(int);
extern int outer_break(int);
extern int outer_continue(int);
extern int range_down(int);
extern int range_down_exclusive(int);
extern int unary_plus(int);
extern int array_literal_sum(void);
extern int array_index_assign(int);
extern int array_length(int32_t *);
extern int array_for_in_sum(int32_t *);
extern int array_make_and_sum(int);
extern int string_length(uint16_t *);
extern int string_concat_length(uint16_t *, uint16_t *);
extern int string_literal_length(void);
extern int identity_int(void);
extern int identity_bool(void);
extern int first_int(void);
extern int first_bool(void);
extern int pair_head_int(void);
extern int pair_head_bool(void);
extern int first_of_or(int32_t *, int);
extern int adder_result(void);
extern int adder_twice(int, int);
extern int apply_twice_literal(int);
extern int apply_twice_adder(void);
extern int mutable_counter(void);
extern int counter_with_param(int);
extern int curried(void);
extern int ask_once(void);
extern int ask_twice(void);
extern int ask_fallback(void);
extern int ask_nested(void);
extern int ask_multi_dispatch(void);
extern int ask_two_clauses(void);
extern int ask_early_return(void);
extern int ask_break(void);
extern int ask_continue(void);
extern int fn_array_apply(void);
extern int fn_array_for_in(void);
extern int fn_array_push(void);
extern int string_array_total_length(void);
extern int nested_array_sum(void);
extern int deep_array_sum(void);
extern int string_array_first_length(uint16_t **);
extern int string_array_replace_first(void);
extern int string_concat_drop(void);
extern int make_string_array_drop(void);
extern int nested_drop(void);
extern int return_and_drop(void);
extern int int_to_string_len(int);
extern int int_to_string_value(int);
extern int bool_to_string_len(int);
extern int string_to_string_len(uint16_t *);
extern int parse_int_value(uint16_t *);
extern int parse_int_negative(uint16_t *);
extern int push_int(void);
extern int push_bool(void);
extern int push_string(void);
extern int append_int(void);
extern int append_bool(void);
extern int append_string(void);
extern int map_int_sum(void);
extern int map_int_to_string(void);
extern int filter_even_length(void);
extern int filter_string_length(void);
extern int println_int(void);
extern int println_string(void);
extern int println_bool(void);
extern int print_int(void);
extern int println_array_int(void);
extern int println_array_string(void);
extern int println_array_nested(void);
extern int println_bytes(void);
extern int print_array_bool(void);
extern int array_int_to_string_len(void);
extern int array_empty_to_string_len(void);
extern int array_string_to_string_len(void);
extern int array_nested_to_string_len(void);
extern int array_float_to_string_len(void);
extern int array_char_to_string_len(void);
extern int fixed_array_to_string_len(void);
extern int bytes_to_string_len(void);
extern int bytes_escape_to_string_len(void);
extern int bytes_quote_to_string_len(void);
extern int point_sum(void);
extern int point_move(void);
extern int point_make_and_sum(void);
extern int shape_make_circle(void);
extern int shape_make_square(void);
extern int shape_make_dot(void);
extern int greet_point(void);
extern int greet_point_extra(void);
extern int greet_shape(void);
extern int greet_shape_extra(void);
extern int labeled_label_len(void);
extern int labeled_replace_label(void);
extern int labeled_tag_len(void);
extern int vec_array_sum(void);
extern int vec_array_second(void);
extern int vec_array_replace(void);
extern int vec_push(void);
extern int msg_array_sum(void);
extern int msg_array_first(void);
extern int vec_sized_int(void);
extern int vec_sized_bool(void);
extern int greet_point_constrained(void);
extern int greet_shape_constrained(void);
extern int cycle_self(void);
extern int cycle_two(void);
extern int cycle_chain(void);
extern int cycle_array_ring(void);
extern int discard_closures(void);
extern int discard_greeters(void);
extern int discard_nested_closures(void);
extern int handler_apply(void);
extern int handler_make_and_call(void);
extern int op_make(void);
extern int empty_ints(void);
extern int empty_strings(void);
extern int box_int_value(void);
extern int box_string_len(void);
extern int box_of_ints(void);
extern int box_of_point(void);
extern int box_replace_value(void);
extern int box_wrap_value(void);
extern int wrapper_of_string(void);
extern int wrapper_of_ints(void);
extern int wrapper_of_box(void);
extern int box_of_wrapper(void);
extern int box_array_sum(void);
extern int option_some_int(void);
extern int option_none_int(void);
extern int option_some_string(void);
extern int option_none_string(void);
extern int option_some_arr(void);
extern int option_none_arr(void);
extern int option_find_some(void);
extern int option_find_none(void);
extern int option_nested_some(void);
extern int option_nested_inner_none(void);
extern int option_nested_outer_none(void);
extern int option_holder_value(void);
extern int option_array_some(void);
extern int option_array_none(void);
extern int array_get_first(int32_t *);
extern int array_get_last(int32_t *);
extern int array_get_oob(void);
extern int array_get_negative(void);
extern int array_get_string_len(void);
extern int array_get_string_oob(void);
extern int array_get_bool(void);
extern int array_set_int(void);
extern int array_set_string(void);
extern int array_set_bool(void);
extern int array_set_preserves(void);
extern int array_contains_int(void);
extern int array_contains_int_missing(void);
extern int array_contains_empty(void);
extern int array_contains_string(void);
extern int array_contains_string_missing(void);
extern int array_contains_bool(void);
extern int array_slice_middle(void);
extern int array_slice_to_end(void);
extern int array_slice_empty(void);
extern int array_slice_first(void);
extern int array_slice_string(void);
extern int array_view_middle(void);
extern int array_view_length(void);
extern int array_view_to_end(void);
extern int array_view_from_start(void);
extern int array_view_empty(void);
extern int array_view_get(void);
extern int array_view_contains(void);
extern int array_view_sees_mutation(void);
extern int array_view_of_view(void);
extern int array_view_string(void);
extern int array_view_keeps_backing_alive(void);
extern int array_view_bool(void);
extern int mut_array_view_set(void);
extern int mut_array_view_index(void);
extern int mut_array_view_boundaries(void);
extern int mut_array_view_read_back(void);
extern int mut_array_view_of_view(void);
extern int mut_array_view_exact_view(void);
extern int mut_array_view_length(void);
extern int mut_array_view_get(void);
extern int mut_array_view_get_none(void);
extern int mut_array_view_contains(void);
extern int string_contains_sub(void);
extern int string_contains_missing(void);
extern int string_contains_empty_needle(void);
extern int string_contains_longer_needle(void);
extern int string_contains_empty(void);
extern int string_substring_middle(void);
extern int string_substring_to_end(void);
extern int string_substring_empty(void);
extern int string_substring_first(void);
extern int string_substring_full(void);
extern int string_find_world(void);
extern int string_find_missing(void);
extern int string_find_empty_needle(void);
extern int string_find_longer_needle(void);
extern int string_find_empty(void);
extern int string_find_first(void);
extern int string_index_of_alias(void);
extern int string_split_length(void);
extern int string_split_first_len(void);
extern int string_split_second_len(void);
extern int string_split_last_len(void);
extern int string_split_missing(void);
extern int string_split_missing_first_len(void);
extern int string_split_consecutive(void);
extern int string_split_consecutive_empty(void);
extern int string_split_leading(void);
extern int string_split_trailing(void);
extern int string_split_multi_sep(void);
extern int string_split_multi_sep_piece(void);
extern int string_split_empty_sep(void);
extern int string_split_empty_sep_first(void);
extern int string_split_empty_sep_second(void);
extern int string_split_empty_string(void);
extern int string_split_empty_no_sep(void);
extern int string_split_empty_no_sep_first(void);
extern int string_split_astral_piece(void);
extern int string_trim_default(void);
extern int string_trim_whitespace(void);
extern int string_trim_chars(void);
extern int string_trim_all(void);
extern int string_trim_empty(void);
extern int string_trim_noop(void);
extern int string_trim_mixed(void);
extern int string_trim_interior(void);
extern int string_trim_chars_empty(void);
extern int string_to_lower_len(void);
extern int string_to_lower_contains(void);
extern int string_to_lower_mixed(void);
extern int string_to_lower_noop(void);
extern int string_to_lower_astral(void);
extern int string_to_lower_astral_len(void);
extern int string_to_lower_empty(void);
extern int string_to_upper_len(void);
extern int string_to_upper_contains(void);
extern int string_to_upper_mixed(void);
extern int string_to_upper_noop(void);
extern int string_to_upper_astral(void);
extern int string_to_upper_astral_len(void);
extern int string_to_upper_empty(void);
extern int64_t i64_wrap_add(void);
extern int64_t i64_wrap_mul(void);
extern int64_t i64_div_trunc(void);
extern int64_t i64_rem_sign(void);
extern int64_t i64_shl_mask(void);
extern int64_t i64_shr_arith(void);
extern int64_t i64_neg_min(void);
extern int64_t i64_bitwise(void);
extern int i64_match(void);
extern int64_t i64_aug_add(void);
extern int64_t i64_array_sum(void);
extern int64_t i64_array_push(void);
extern int i64_to_string_len(void);
extern int64_t i64_parse_min(uint16_t *);
extern int parse_int_hex(uint16_t *);
extern int parse_int_underscore(uint16_t *);
extern int64_t parse_int64_hex(uint16_t *);
extern uint32_t parse_uint_hex(uint16_t *);
extern uint64_t parse_uint64_hex(uint16_t *);
extern double double_parse_underscore(uint16_t *);
extern uint32_t uint_wrap_add(void);
extern uint32_t uint_wrap_sub(void);
extern uint32_t uint_div_high(void);
extern uint32_t uint_rem_high(void);
extern int uint_cmp_high(void);
extern uint32_t uint_shr_logical(void);
extern uint32_t uint_shl_mask(void);
extern uint32_t uint_neg(void);
extern int uint_to_string_len(void);
extern uint32_t uint_parse_max(uint16_t *);
extern uint32_t uint32_alias_add(uint32_t, uint32_t);
extern uint64_t uint64_wrap_add(void);
extern uint64_t uint64_div_high(void);
extern uint64_t uint64_rem_high(void);
extern uint64_t uint64_shr_logical(void);
extern uint64_t uint64_shl_mask(void);
extern int uint64_cmp_high(void);
extern int uint64_to_string_len(void);
extern uint64_t uint64_parse_max(uint16_t *);
extern int int16_wrap_add(void);
extern int int16_wrap_mul(void);
extern int int16_lit_trunc(void);
extern int int16_div(void);
extern int int16_shr_arith(void);
extern int int16_to_string_len(void);
extern int uint16_wrap_add(void);
extern int uint16_wrap_sub(void);
extern int uint16_lit_trunc(void);
extern int uint16_shr_logical(void);
extern int uint16_cmp(void);
extern int64_t big_counter_add(void);
extern uint32_t big_counter_count(void);
extern int int32_alias(int, int);
extern float float_add(float, float);
extern float float_ops(float, float, float, float, float);
extern float float_rem(float, float);
extern int float_cmp(float, float);
extern float float_neg(float);
extern float float_const(void);
extern float float_aug(void);
extern int float_to_string_len(float);
extern double double_add(double, double);
extern double double_ops(double, double, double, double, double);
extern double double_rem(double, double);
extern int double_cmp(double, double);
extern double double_neg(double);
extern double double_const(void);
extern double double_aug(void);
extern int double_to_string_len(double);
extern float float_array_sum(void);
extern double double_array_push_sum(void);
extern double double_parse(uint16_t *);
extern int byte_wrap_add(void);
extern int byte_wrap_mul(void);
extern int byte_wrap_sub(void);
extern int byte_div(void);
extern int byte_rem(void);
extern int byte_shl_trunc(void);
extern int byte_shr_logical(void);
extern int byte_bitwise(void);
extern int byte_cmp(void);
extern int byte_conv(void);
extern int byte_lit_trunc(void);
extern int byte_char(void);
extern int byte_to_string_len(void);
extern int byte_array_sum(void);
extern int byte_array_push(void);
extern int byte_array_push_sum(void);
extern int byte_array_append(void);
extern int byte_match(void);
extern int int_lnot(void);
extern int int_lnot_var(int);
extern uint32_t uint_lnot(void);
extern int64_t int64_lnot(void);
extern uint64_t uint64_lnot(void);
extern int int16_lnot(void);
extern int uint16_lnot(void);
extern int byte_lnot(void);
extern int int_shl_mask(void);
extern int int_shr_arith(void);
extern uint32_t uint_shr_mask(void);
extern int int_bitwise(void);
extern int string_cmp_shortlex(void);
extern int string_cmp_prefix(void);
extern int string_cmp_empty(void);
extern int string_cmp_unicode(void);
extern int string_cmp_params(uint16_t *, uint16_t *);
extern int string_concat_empty(void);
extern int string_concat_params(uint16_t *, uint16_t *);
extern int string_eq_unicode(void);
extern int chain_nested(void);
extern int hashmap_int_get_hit(void);
extern int hashmap_int_get_miss(void);
extern int hashmap_int_upsert(void);
extern int hashmap_int_upsert_value(void);
extern int hashmap_int_length(void);
extern int hashmap_int_remove(void);
extern int hashmap_int_remove_then_get(void);
extern int hashmap_int_contains(void);
extern int hashmap_string_get(void);
extern int hashmap_string_get_miss(void);
extern int hashmap_string_value(void);
extern int hashmap_string_remove(void);
extern int hashmap_seeded(void);
extern int hashset_int_dedup(void);
extern int hashset_int_contains(void);
extern int hashset_int_remove(void);
extern int hashset_int_to_array(void);
extern int hashset_string(void);
extern int hashmap_clear_length(void);
extern int hashmap_clear_then_get(void);
extern int hashmap_is_empty(void);
extern int hashset_clear_is_empty(void);
extern int hashmap_get_or_default_hit(void);
extern int hashmap_get_or_default_miss(void);
extern int hashmap_update_insert(void);
extern int hashmap_update_existing(void);
extern int hashmap_update_remove(void);
extern int hashmap_remove_and_get(void);
extern int hashmap_remove_and_get_miss(void);
extern int hashmap_copy_independent(void);
extern int hashset_copy_independent(void);
extern int hashmap_keys_collect(void);
extern int hashmap_values_collect(void);
extern int hashmap_iter_count(void);
extern int hashset_iter_count(void);
extern int hashmap_iter_pairs_sum(void);
extern int iter_map_collect(void);
extern int iter_filter_length(void);
extern int iter_range_collect(void);
extern int iter_chain_map_filter(void);
extern int iter_range_inclusive_collect(void);
extern int iter_range_reverse_collect(void);
extern int iter_empty_collect(void);
extern int iter_take_collect(void);
extern int iter_take_over_length(void);
extern int iter_take_zero(void);
extern int iter_drop_collect(void);
extern int iter_drop_over_length(void);
extern int iter_drop_zero(void);
extern int iter_zip_shorter(void);
extern int iter_zip_length(void);
extern int iter_zip_range_string(void);
extern int iter_concat_collect(void);
extern int iter_concat_empty_first(void);
extern int iter_concat_empty_second(void);
extern int iter_find_first_hit(void);
extern int iter_find_first_miss(void);
extern int iter_any_true(void);
extern int iter_any_false(void);
extern int iter_any_short_circuit(void);
extern int iter_all_true(void);
extern int iter_all_short_circuit(void);
extern int iter_fold_sum(void);
extern int iter_fold_empty_init(void);
extern int iter_fold_product(void);
extern int iter_fold_string_concat(void);
extern int iter_take_map_chain(void);
extern int iter_drop_filter_chain(void);
extern int iter_zip_take_chain(void);
extern int string_iter_ascii_collect(void);
extern int string_iter_count_multibyte(void);
extern int string_iter_emoji_count(void);
extern int string_iter_emoji_codepoint(void);
extern int string_iter_multibyte_codepoints(void);
extern int string_iter_filter(void);
extern int string_iter_map_ints(void);
extern int string_iter_take(void);
extern int string_iter_drop(void);
extern int string_iter_fold(void);
extern int string_iter_find_first(void);
extern int string_iter_empty(void);
extern int string_iter_let_mut(void);
extern int string_iter_concat(void);
extern int fixedarray_int_literal(void);
extern int fixedarray_string_length(void);
extern int fixedarray_make(void);
extern int fixedarray_makei(void);
extern int fixedarray_make_empty(void);
extern int fixedarray_from_array(void);
extern int fixedarray_from_view(void);
extern int fixedarray_from_fixed_array(void);
extern int fixedarray_get(void);
extern int fixedarray_get_none(void);
extern int fixedarray_contains(void);
extern int fixedarray_is_empty(void);
extern int fixedarray_view(void);
extern int fixedarray_set(void);
extern int block_break_skip(void);
extern int block_break_mut(void);
extern int nested_block_break(void);
extern int loop_block_break(int);
extern int block_continue_loop(int);
extern int valued_block_two(int, int);
extern int valued_block_mixed(int);
extern int valued_block_string(int);
extern int valued_block_array(int);
extern int while_valued(int);
extern int for_valued(int);
extern int range_valued(int);
extern int array_valued(int32_t *);
extern int while_valued_string(int);
extern int parse_int_or(uint16_t *, int);
extern int parse_int_or_msg(uint16_t *, int);
extern int64_t parse_int64_or(uint16_t *);
extern uint32_t parse_uint_or(uint16_t *);
extern double parse_double_or(uint16_t *);
extern int maybe_fail_or(int, int);
extern int nested_parse(uint16_t *);
extern int loop_raise(int);
extern int try_break(int);
extern int try_return(int);
extern int grade(int);
extern int rev_range(int);
extern int oddish(int);
extern int or_range(int);
extern int range64(int64_t);
extern int greet(uint16_t *);
extern int bytes_lit_length(void);
extern int bytes_lit_index(void);
extern int bytes_make_length(void);
extern int bytes_make_index(void);
extern int bytes_make_negative(void);
extern int bytes_concat_length(void);
extern int bytes_concat_index(void);
extern int bytes_from_array_length(void);
extern int bytes_from_array_index(void);
extern int bytes_to_array_length(void);
extern int bytes_to_array_index(void);
extern int string_to_bytes_length(void);
extern int string_to_bytes_index(void);
extern int bytes_get_some(void);
extern int bytes_get_none(void);
extern int bytes_lit_escape_index(void);
extern int bytes_is_empty_empty(void);
extern int bytes_is_empty_nonempty(void);
extern int bytes_makei_length(void);
extern int bytes_makei_index(void);
extern int bytes_makei_negative(void);
extern int bytes_get_view_length(void);
extern int bytes_get_view_index(void);
extern int bytes_get_view_none(void);
extern int bytes_get_view_is_empty(void);
extern int bytes_subbytes_length(void);
extern int bytes_subbytes_index(void);
extern int bytes_subbytes_default_end(void);
extern int bytes_subbytes_empty(void);
extern int bytes_set_readback(void);
extern int bytes_set_keeps_other(void);
extern int char_ascii_code(void);
extern int char_eacute_code(void);
extern int char_cjk_code(void);
extern int char_astral_code(void);
extern int char_escape_code(void);
extern int char_hex_escape_code(void);
extern unsigned char_to_uint(void);
extern int char_param_code(int);
extern int char_param_call(void);
extern int char_compare(void);
extern int char_equality(void);
extern int char_match(void);
extern int char_to_string_len_ascii(void);
extern int char_to_string_len_bmp(void);
extern int char_to_string_len_astral(void);
extern int char_to_string_roundtrip(void);
extern int char_to_string_concat_len(void);
extern int char_to_bytes_len(void);
extern int char_to_bytes_index(void);
extern int char_to_bytes_astral_len(void);
extern int char_to_bytes_astral_first(void);
extern int char_to_bytes_astral_second(void);
extern int int_to_char_some(void);
extern int int_to_char_none(void);
extern int int_to_char_surrogate_none(void);
extern int uint_to_char(void);
extern int byte_to_char(void);
extern int char_array_sum(void);
extern int char_array_push(void);
extern int char_array_push_sum(void);
extern int char_array_get_some(void);
extern int char_array_get_none(void);
extern int char_array_contains(void);
extern int char_array_set(void);
extern int array_rev_empty(void);
extern int array_rev_single(void);
extern int array_rev_multi(void);
extern int array_rev_keeps_source(void);
extern int array_rev_string(void);
extern int array_rev_in_place(void);
extern int array_rev_in_place_empty(void);
extern int array_rev_in_place_single(void);
extern int array_sort_sorted(void);
extern int array_sort_descending(void);
extern int array_sort_duplicates(void);
extern int array_sort_float(void);
extern int array_sort_double(void);
extern int array_sort_uint(void);
extern int64_t array_sort_int64(void);
extern int array_sort_byte(void);
extern int array_contains_all_true(void);
extern int array_contains_all_missing(void);
extern int array_contains_all_empty_needles(void);
extern int array_contains_all_string(void);
extern int array_contains_all_duplicate_needle(void);
extern int array_concat_int(void);
extern int array_concat_with_empty_left(void);
extern int array_concat_with_empty_right(void);
extern int array_concat_string(void);
extern int array_concat_keeps_sources(void);
extern int array_copy_int(void);
extern int array_copy_empty(void);
extern int array_copy_independent(void);
extern int array_copy_string(void);
extern int tuple_make_sum(void);
extern int tuple_field_mixed(void);
extern int tuple_destructure(void);
extern int tuple_nested_destructure(void);
extern int tuple_param_and_return(void);
extern int tuple_nested_option_guard(void);
extern int tuple_guard_multi(void);
extern int tuple_nested_pattern(void);
extern int tuple_array_pattern_rest(void);
extern int tuple_array_pattern_tail(void);
extern int tuple_array_pattern_fixed(void);
extern int tuple_array_pattern_mismatch(void);
extern int tuple_in_struct(void);
extern int tuple_in_enum(void);
extern int tuple_of_tuples(void);

extern void mb_register_layouts(void);
extern void mb_flush_cycles(void);
extern int64_t mb_live_count(void);
#endif

int main(void) {
  // Register cycle-collection child-offset layouts before any
  // generated function allocates a struct/enum object.
  mb_register_layouts();
  printf("fib(10)=%d\n", fib(10));
  printf("fib(12)=%d\n", fib(12));

  printf("classify(0,true)=%d\n", classify(0, 1));
  printf("classify(1,true)=%d\n", classify(1, 1));
  printf("classify(5,true)=%d\n", classify(5, 1));
  printf("classify(3,false)=%d\n", classify(3, 0));
  printf("classify(4,false)=%d\n", classify(4, 0));
  printf("classify(7,false)=%d\n", classify(7, 0));

  printf("bool_match(true)=%d\n", bool_match(1));
  printf("bool_match(false)=%d\n", bool_match(0));
  printf("bool_same(true,true)=%d\n", bool_same(1, 1));
  printf("bool_same(true,false)=%d\n", bool_same(1, 0));

  printf("arithmetic(9,2)=%d\n", arithmetic(9, 2));
  printf("arithmetic(20,6)=%d\n", arithmetic(20, 6));

  printf("negate(7)=%d\n", negate(7));
  printf("negate(-5)=%d\n", negate(-5));

  printf("compare(1,2)=%d\n", compare(1, 2));
  printf("compare(-5,2)=%d\n", compare(-5, 2));
  printf("compare(5,3)=%d\n", compare(5, 3));
  printf("compare(-1,-1)=%d\n", compare(-1, -1));

  printf("different_only(3,4)=%d\n", different_only(3, 4));
  printf("different_only(3,3)=%d\n", different_only(3, 3));

  printf("is_positive(5)=%d\n", is_positive(5));
  printf("is_positive(-3)=%d\n", is_positive(-3));

  printf("maybe_bump(5,true)=%d\n", maybe_bump(5, 1));
  printf("maybe_bump(5,false)=%d\n", maybe_bump(5, 0));

  echo_unit(42);
  printf("unit_arg(NULL,9)=%d\n", unit_arg(NULL, 9));

  printf("sum_to(10)=%d\n", sum_to(10));
  printf("sum_to(0)=%d\n", sum_to(0));
  printf("sum_to(100)=%d\n", sum_to(100));
  printf("sum_range(10)=%d\n", sum_range(10));
  printf("sum_range(5)=%d\n", sum_range(5));
  printf("count_down(7)=%d\n", count_down(7));
  printf("count_down(0)=%d\n", count_down(0));
  // n > 0 short-circuits bump for n <= 0 (hits stay 0); for n > 0 the RHS
  // runs once per iteration: 4 hits. n < 0 short-circuits the || RHS, so
  // hits += 10 four times for n < 0; for n >= 0 the RHS bump(n) > 100 is
  // false, adding nothing.
  printf("short_circuit_probe(2)=%d\n", short_circuit_probe(2));
  printf("short_circuit_probe(0)=%d\n", short_circuit_probe(0));
  printf("short_circuit_probe(-1)=%d\n", short_circuit_probe(-1));
  printf("recursive_rhs(3)=%d\n", recursive_rhs(3));
  printf("recursive_rhs(101)=%d\n", recursive_rhs(101));
  printf("recursive_rhs(-5)=%d\n", recursive_rhs(-5));
  // 0..<n sums 0..n-1; 0..=n sums 0..n; range_count counts 0..n.
  printf("range_sum(10)=%d\n", range_sum(10));
  printf("range_sum(0)=%d\n", range_sum(0));
  printf("range_sum_inclusive(10)=%d\n", range_sum_inclusive(10));
  printf("range_sum_inclusive(0)=%d\n", range_sum_inclusive(0));
  printf("range_count(5)=%d\n", range_count(5));
  // capped_sum: i=1,2 added; i=3 skipped (continue); i=4,5,6 added;
  // i=7 breaks before adding. Total 1+2+4+5+6 = 18, regardless of n >= 7.
  printf("capped_sum(10)=%d\n", capped_sum(10));
  printf("capped_sum(3)=%d\n", capped_sum(3));
  // outer_break exits the outer loop on the first inner iteration.
  printf("outer_break(5)=%d\n", outer_break(5));
  // outer_continue jumps back to the outer condition every iteration, so
  // the `hits = hits + 100` line never runs.
  printf("outer_continue(5)=%d\n", outer_continue(5));
  // n>=..0 sums n..0; n>..0 sums n..1 (5+4+3+2+1 = 15 for n=5).
  printf("range_down(5)=%d\n", range_down(5));
  printf("range_down_exclusive(5)=%d\n", range_down_exclusive(5));
  printf("unary_plus(7)=%d\n", unary_plus(7));
  printf("unary_plus(-3)=%d\n", unary_plus(-3));

  printf("array_literal_sum()=%d\n", array_literal_sum());
  // n=10: xs becomes [10, 12, 30, 4] -> 56. n=0: [0, 2, 0, 4] -> 6.
  printf("array_index_assign(10)=%d\n", array_index_assign(10));
  printf("array_index_assign(0)=%d\n", array_index_assign(0));

  // Build Array[Int] / String objects in the moonbit_object header
  // layout (rc in the low word, len in meta) to pass to the frontend
  // functions; payload follows the 8-byte header.
  {
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    int32_t data[5] = {5, 10, 15, 20, 25};
    struct mb_object *arr = (struct mb_object *)malloc(sizeof(*arr) +
                                                       sizeof(data));
    // Ownership transfer: each frontend call drops the parameter, so
    // grant one reference per call plus one C-owned reference.
    arr->rc = (3 << 5) | 1;
    arr->len = 5;
    memcpy(arr + 1, data, sizeof(data));
    printf("array_length(5 elems)=%d\n", array_length((int32_t *)(arr + 1)));
    printf("array_for_in_sum(5 elems)=%d\n",
           array_for_in_sum((int32_t *)(arr + 1)));
    free(arr);
  }
  // [n, n+1, n+2] summed: 3n + 3.
  printf("array_make_and_sum(10)=%d\n", array_make_and_sum(10));
  printf("array_make_and_sum(-1)=%d\n", array_make_and_sum(-1));
  {
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    uint16_t hello[6] = {'h', 'e', 'l', 'l', 'o', 0};
    uint16_t world[6] = {'w', 'o', 'r', 'l', 'd', 0};
    struct mb_object *s1 = (struct mb_object *)malloc(sizeof(*s1) +
                                                      sizeof(hello));
    // s1 is passed to two calls, each of which drops its parameter;
    // grant one reference per call plus one C-owned reference.
    s1->rc = (3 << 5) | 1;
    s1->len = 5;
    memcpy(s1 + 1, hello, sizeof(hello));
    struct mb_object *s2 = (struct mb_object *)malloc(sizeof(*s2) +
                                                      sizeof(world));
    s2->rc = (2 << 5) | 1;
    s2->len = 5;
    memcpy(s2 + 1, world, sizeof(world));
    printf("string_length(hello)=%d\n", string_length((uint16_t *)(s1 + 1)));
    printf("string_concat_length(hello,world)=%d\n",
           string_concat_length((uint16_t *)(s1 + 1), (uint16_t *)(s2 + 1)));
    free(s1);
    free(s2);
  }
  printf("string_literal_length()=%d\n", string_literal_length());

  // Generics: monomorphized instances identity__Int / identity__Bool /
  // first_of__Int / first_of__Bool / pair_head__Int / pair_head__Bool.
  printf("identity_int()=%d\n", identity_int());
  printf("identity_bool()=%d\n", identity_bool());
  printf("first_int()=%d\n", first_int());
  printf("first_bool()=%d\n", first_bool());
  printf("pair_head_int()=%d\n", pair_head_int());
  printf("pair_head_bool()=%d\n", pair_head_bool());
  {
    // first_of_or([9, 8], 42): the length > 0 branch reads xs[0] = 9.
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    int32_t data[2] = {9, 8};
    struct mb_object *arr = (struct mb_object *)malloc(sizeof(*arr) +
                                                       sizeof(data));
    arr->rc = (2 << 5) | 1;
    arr->len = 2;
    memcpy(arr + 1, data, sizeof(data));
    printf("first_of_or([9,8],42)=%d\n", first_of_or((int32_t *)(arr + 1), 42));
    free(arr);
  }
  // Closures: environment capture by value and by alloca pointer,
  // higher-order parameters and returned function values.
  printf("adder_result()=%d\n", adder_result());
  printf("adder_twice(10,5)=%d\n", adder_twice(10, 5));
  printf("apply_twice_literal(3)=%d\n", apply_twice_literal(3));
  printf("apply_twice_adder()=%d\n", apply_twice_adder());
  printf("mutable_counter()=%d\n", mutable_counter());
  printf("counter_with_param(10)=%d\n", counter_with_param(10));
  printf("curried()=%d\n", curried());
  // Effects: handlers resume with a value, a handler returning without
  // resuming substitutes the operation result, and the innermost
  // handler wins.
  printf("ask_once()=%d\n", ask_once());
  printf("ask_twice()=%d\n", ask_twice());
  printf("ask_fallback()=%d\n", ask_fallback());
  printf("ask_nested()=%d\n", ask_nested());
  printf("ask_multi_dispatch()=%d\n", ask_multi_dispatch());
  printf("ask_two_clauses()=%d\n", ask_two_clauses());
  // Effects: early return/break/continue inside a handle body restore
  // the handler stack before exiting.
  printf("ask_early_return()=%d\n", ask_early_return());
  printf("ask_break()=%d\n", ask_break());
  printf("ask_continue()=%d\n", ask_continue());
  // Arrays of function values: kind-3 closure environments stored as
  // reference-array elements, called through indexing and for-in.
  printf("fn_array_apply()=%d\n", fn_array_apply());
  printf("fn_array_for_in()=%d\n", fn_array_for_in());
  printf("fn_array_push()=%d\n", fn_array_push());

  // Reference-element arrays (Array[String] / Array[Array[Int]]):
  // for-in sums element lengths, nested indexing walks ref-arrays.
  printf("string_array_total_length()=%d\n", string_array_total_length());
  printf("nested_array_sum()=%d\n", nested_array_sum());
  printf("deep_array_sum()=%d\n", deep_array_sum());
  {
    // Build an Array[String] by hand in the moonbit_object layout:
    // REF_ARRAY header (kind 2) + two String payload pointers.
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    uint16_t hello[6] = {'h', 'e', 'l', 'l', 'o', 0};
    uint16_t world[6] = {'w', 'o', 'r', 'l', 'd', 0};
    struct mb_object *s1 = (struct mb_object *)malloc(sizeof(*s1) +
                                                      sizeof(hello));
    s1->rc = (2 << 5) | 1;
    s1->len = 5;
    memcpy(s1 + 1, hello, sizeof(hello));
    struct mb_object *s2 = (struct mb_object *)malloc(sizeof(*s2) +
                                                      sizeof(world));
    s2->rc = (2 << 5) | 1;
    s2->len = 5;
    memcpy(s2 + 1, world, sizeof(world));
    void *elems[2] = {(void *)(s1 + 1), (void *)(s2 + 1)};
    struct mb_object *arr = (struct mb_object *)malloc(sizeof(*arr) +
                                                       sizeof(elems));
    arr->rc = (1 << 5) | 2;
    arr->len = 2;
    memcpy(arr + 1, elems, sizeof(elems));
    // string_array_first_length drops its borrowed xs, but the caller
    // still owns the array and both strings: bump each count so the
    // frontend's decrefs only cancel its own borrows.
    arr->rc += 1 << 5;
    s1->rc += 1 << 5;
    s2->rc += 1 << 5;
    printf("string_array_first_length(hello,world)=%d\n",
           string_array_first_length((uint16_t **)(arr + 1)));
    arr->rc -= 1 << 5;
    s1->rc -= 1 << 5;
    s2->rc -= 1 << 5;
    free(arr);
    free(s1);
    free(s2);
  }
  printf("string_array_replace_first()=%d\n", string_array_replace_first());
  printf("string_concat_drop()=%d\n", string_concat_drop());
  printf("make_string_array_drop()=%d\n", make_string_array_drop());
  printf("nested_drop()=%d\n", nested_drop());
  printf("return_and_drop()=%d\n", return_and_drop());
  // Reference-count release check: after all the frontend functions
  // above return, every headed object they allocated must have been
  // dropped to zero (the C driver only frees its own allocations).
  // Core-compatibility first step: extern C bindings for
  // println/print, Int/Bool/String to_string, parse_int, and
  // Array push/append/map/filter.
  printf("int_to_string_len(42)=%d\n", int_to_string_len(42));
  printf("int_to_string_len(-7)=%d\n", int_to_string_len(-7));
  printf("int_to_string_len(0)=%d\n", int_to_string_len(0));
  printf("int_to_string_value(123)=%d\n", int_to_string_value(123));
  printf("int_to_string_value(-45)=%d\n", int_to_string_value(-45));
  printf("bool_to_string_len(true)=%d\n", bool_to_string_len(1));
  printf("bool_to_string_len(false)=%d\n", bool_to_string_len(0));
  {
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    uint16_t hello[6] = {'h', 'e', 'l', 'l', 'o', 0};
    struct mb_object *s1 = (struct mb_object *)malloc(sizeof(*s1) +
                                                      sizeof(hello));
    // Each call decrefs its String argument once (parse_int) or
    // takes a fresh owned reference (to_string), so grant one
    // reference per call plus one C-owned reference.
    s1->rc = (3 << 5) | 1;
    s1->len = 5;
    memcpy(s1 + 1, hello, sizeof(hello));
    printf("string_to_string_len(hello)=%d\n",
           string_to_string_len((uint16_t *)(s1 + 1)));
    uint16_t digits[5] = {'4', '2', 0, 0, 0};
    struct mb_object *s2 = (struct mb_object *)malloc(sizeof(*s2) +
                                                      sizeof(digits));
    // One C-owned reference plus one for the parse_int call (the
    // runtime decrefs the call's fresh owned reference itself).
    s2->rc = (2 << 5) | 1;
    s2->len = 2;
    memcpy(s2 + 1, digits, sizeof(digits));
    printf("parse_int_value(\"42\")=%d\n", parse_int_value((uint16_t *)(s2 + 1)));
    uint16_t neg[5] = {'-', '7', 0, 0, 0};
    struct mb_object *s3 = (struct mb_object *)malloc(sizeof(*s3) +
                                                      sizeof(neg));
    // One C-owned reference plus one for the parse_int call.
    s3->rc = (2 << 5) | 1;
    s3->len = 2;
    memcpy(s3 + 1, neg, sizeof(neg));
    printf("parse_int_negative(\"-7\")=%d\n",
           parse_int_negative((uint16_t *)(s3 + 1)));
    free(s1);
    free(s2);
    free(s3);
  }
  printf("push_int()=%d\n", push_int());
  printf("push_bool()=%d\n", push_bool());
  printf("push_string()=%d\n", push_string());
  printf("append_int()=%d\n", append_int());
  printf("append_bool()=%d\n", append_bool());
  printf("append_string()=%d\n", append_string());
  printf("map_int_sum()=%d\n", map_int_sum());
  printf("map_int_to_string()=%d\n", map_int_to_string());
  printf("filter_even_length()=%d\n", filter_even_length());
  printf("filter_string_length()=%d\n", filter_string_length());
  printf("println_int()=%d\n", println_int());
  printf("println_string()=%d\n", println_string());
  printf("println_bool()=%d\n", println_bool());
  printf("print_int()=%d\n", print_int());
  printf("println_array_int()=%d\n", println_array_int());
  printf("println_array_string()=%d\n", println_array_string());
  printf("println_array_nested()=%d\n", println_array_nested());
  printf("println_bytes()=%d\n", println_bytes());
  printf("print_array_bool()=%d\n", print_array_bool());
  printf("array_int_to_string_len()=%d\n", array_int_to_string_len());
  printf("array_empty_to_string_len()=%d\n", array_empty_to_string_len());
  printf("array_string_to_string_len()=%d\n", array_string_to_string_len());
  printf("array_nested_to_string_len()=%d\n", array_nested_to_string_len());
  printf("array_float_to_string_len()=%d\n", array_float_to_string_len());
  printf("array_char_to_string_len()=%d\n", array_char_to_string_len());
  printf("fixed_array_to_string_len()=%d\n", fixed_array_to_string_len());
  printf("bytes_to_string_len()=%d\n", bytes_to_string_len());
  printf("bytes_escape_to_string_len()=%d\n", bytes_escape_to_string_len());
  printf("bytes_quote_to_string_len()=%d\n", bytes_quote_to_string_len());
  printf("point_sum()=%d\n", point_sum());
  printf("point_move()=%d\n", point_move());
  printf("point_make_and_sum()=%d\n", point_make_and_sum());
  printf("shape_make_circle()=%d\n", shape_make_circle());
  printf("shape_make_square()=%d\n", shape_make_square());
  printf("shape_make_dot()=%d\n", shape_make_dot());
  printf("greet_point()=%d\n", greet_point());
  printf("greet_point_extra()=%d\n", greet_point_extra());
  printf("greet_shape()=%d\n", greet_shape());
  printf("greet_shape_extra()=%d\n", greet_shape_extra());
  printf("labeled_label_len()=%d\n", labeled_label_len());
  printf("labeled_replace_label()=%d\n", labeled_replace_label());
  printf("labeled_tag_len()=%d\n", labeled_tag_len());
  printf("vec_array_sum()=%d\n", vec_array_sum());
  printf("vec_array_second()=%d\n", vec_array_second());
  printf("vec_array_replace()=%d\n", vec_array_replace());
  printf("vec_push()=%d\n", vec_push());
  printf("msg_array_sum()=%d\n", msg_array_sum());
  printf("msg_array_first()=%d\n", msg_array_first());
  printf("vec_sized_int()=%d\n", vec_sized_int());
  printf("vec_sized_bool()=%d\n", vec_sized_bool());
  printf("greet_point_constrained()=%d\n", greet_point_constrained());
  printf("greet_shape_constrained()=%d\n", greet_shape_constrained());
  printf("cycle_self()=%d\n", cycle_self());
  printf("cycle_two()=%d\n", cycle_two());
  printf("cycle_chain()=%d\n", cycle_chain());
  printf("cycle_array_ring()=%d\n", cycle_array_ring());
  // Create-and-discard closures: the headed kind-3 environments
  // (including one capturing a String and one capturing another
  // closure) must be reclaimed by reference counting, so the final
  // mb_live_count() check still reads 0 without cycle collection.
  printf("discard_closures()=%d\n", discard_closures());
  printf("discard_greeters()=%d\n", discard_greeters());
  printf("discard_nested_closures()=%d\n", discard_nested_closures());
  // Struct field / enum variant function values and `let mut`
  // annotations driving empty array literals.
  printf("handler_apply()=%d\n", handler_apply());
  printf("handler_make_and_call()=%d\n", handler_make_and_call());
  printf("op_make()=%d\n", op_make());
  printf("empty_ints()=%d\n", empty_ints());
  printf("empty_strings()=%d\n", empty_strings());
  printf("box_int_value()=%d\n", box_int_value());
  printf("box_string_len()=%d\n", box_string_len());
  printf("box_of_ints()=%d\n", box_of_ints());
  printf("box_of_point()=%d\n", box_of_point());
  printf("box_replace_value()=%d\n", box_replace_value());
  printf("box_wrap_value()=%d\n", box_wrap_value());
  printf("wrapper_of_string()=%d\n", wrapper_of_string());
  printf("wrapper_of_ints()=%d\n", wrapper_of_ints());
  printf("wrapper_of_box()=%d\n", wrapper_of_box());
  printf("box_of_wrapper()=%d\n", box_of_wrapper());
  printf("box_array_sum()=%d\n", box_array_sum());
  printf("option_some_int()=%d\n", option_some_int());
  printf("option_none_int()=%d\n", option_none_int());
  printf("option_some_string()=%d\n", option_some_string());
  printf("option_none_string()=%d\n", option_none_string());
  printf("option_some_arr()=%d\n", option_some_arr());
  printf("option_none_arr()=%d\n", option_none_arr());
  printf("option_find_some()=%d\n", option_find_some());
  printf("option_find_none()=%d\n", option_find_none());
  printf("option_nested_some()=%d\n", option_nested_some());
  printf("option_nested_inner_none()=%d\n", option_nested_inner_none());
  printf("option_nested_outer_none()=%d\n", option_nested_outer_none());
  printf("option_holder_value()=%d\n", option_holder_value());
  printf("option_array_some()=%d\n", option_array_some());
  printf("option_array_none()=%d\n", option_array_none());
  // Ownership transfer: each frontend call drops the parameter, so
  // grant one reference per call plus one C-owned reference.
  {
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    int32_t data[3] = {10, 20, 30};
    struct mb_object *arr = (struct mb_object *)malloc(sizeof(*arr) +
                                                       sizeof(data));
    arr->rc = (3 << 5) | 1;
    arr->len = 3;
    memcpy(arr + 1, data, sizeof(data));
    printf("array_get_first()=%d\n", array_get_first((int32_t *)(arr + 1)));
    printf("array_get_last()=%d\n", array_get_last((int32_t *)(arr + 1)));
    free(arr);
  }
  printf("array_get_oob()=%d\n", array_get_oob());
  printf("array_get_negative()=%d\n", array_get_negative());
  printf("array_get_string_len()=%d\n", array_get_string_len());
  printf("array_get_string_oob()=%d\n", array_get_string_oob());
  printf("array_get_bool()=%d\n", array_get_bool());
  printf("array_set_int()=%d\n", array_set_int());
  printf("array_set_string()=%d\n", array_set_string());
  printf("array_set_bool()=%d\n", array_set_bool());
  printf("array_set_preserves()=%d\n", array_set_preserves());
  printf("array_contains_int()=%d\n", array_contains_int());
  printf("array_contains_int_missing()=%d\n", array_contains_int_missing());
  printf("array_contains_empty()=%d\n", array_contains_empty());
  printf("array_contains_string()=%d\n", array_contains_string());
  printf("array_contains_string_missing()=%d\n", array_contains_string_missing());
  printf("array_contains_bool()=%d\n", array_contains_bool());
  printf("array_slice_middle()=%d\n", array_slice_middle());
  printf("array_slice_to_end()=%d\n", array_slice_to_end());
  printf("array_slice_empty()=%d\n", array_slice_empty());
  printf("array_slice_first()=%d\n", array_slice_first());
  printf("array_slice_string()=%d\n", array_slice_string());
  printf("array_view_middle()=%d\n", array_view_middle());
  printf("array_view_length()=%d\n", array_view_length());
  printf("array_view_to_end()=%d\n", array_view_to_end());
  printf("array_view_from_start()=%d\n", array_view_from_start());
  printf("array_view_empty()=%d\n", array_view_empty());
  printf("array_view_get()=%d\n", array_view_get());
  printf("array_view_contains()=%d\n", array_view_contains());
  printf("array_view_sees_mutation()=%d\n", array_view_sees_mutation());
  printf("array_view_of_view()=%d\n", array_view_of_view());
  printf("array_view_string()=%d\n", array_view_string());
  printf("array_view_keeps_backing_alive()=%d\n", array_view_keeps_backing_alive());
  printf("array_view_bool()=%d\n", array_view_bool());
  printf("mut_array_view_set()=%d\n", mut_array_view_set());
  printf("mut_array_view_index()=%d\n", mut_array_view_index());
  printf("mut_array_view_boundaries()=%d\n", mut_array_view_boundaries());
  printf("mut_array_view_read_back()=%d\n", mut_array_view_read_back());
  printf("mut_array_view_of_view()=%d\n", mut_array_view_of_view());
  printf("mut_array_view_exact_view()=%d\n", mut_array_view_exact_view());
  printf("mut_array_view_length()=%d\n", mut_array_view_length());
  printf("mut_array_view_get()=%d\n", mut_array_view_get());
  printf("mut_array_view_get_none()=%d\n", mut_array_view_get_none());
  printf("mut_array_view_contains()=%d\n", mut_array_view_contains());
  printf("string_contains_sub()=%d\n", string_contains_sub());
  printf("string_contains_missing()=%d\n", string_contains_missing());
  printf("string_contains_empty_needle()=%d\n", string_contains_empty_needle());
  printf("string_contains_longer_needle()=%d\n", string_contains_longer_needle());
  printf("string_contains_empty()=%d\n", string_contains_empty());
  printf("string_substring_middle()=%d\n", string_substring_middle());
  printf("string_substring_to_end()=%d\n", string_substring_to_end());
  printf("string_substring_empty()=%d\n", string_substring_empty());
  printf("string_substring_first()=%d\n", string_substring_first());
  printf("string_substring_full()=%d\n", string_substring_full());
  printf("string_find_world()=%d\n", string_find_world());
  printf("string_find_missing()=%d\n", string_find_missing());
  printf("string_find_empty_needle()=%d\n", string_find_empty_needle());
  printf("string_find_longer_needle()=%d\n", string_find_longer_needle());
  printf("string_find_empty()=%d\n", string_find_empty());
  printf("string_find_first()=%d\n", string_find_first());
  printf("string_index_of_alias()=%d\n", string_index_of_alias());
  printf("string_split_length()=%d\n", string_split_length());
  printf("string_split_first_len()=%d\n", string_split_first_len());
  printf("string_split_second_len()=%d\n", string_split_second_len());
  printf("string_split_last_len()=%d\n", string_split_last_len());
  printf("string_split_missing()=%d\n", string_split_missing());
  printf("string_split_missing_first_len()=%d\n", string_split_missing_first_len());
  printf("string_split_consecutive()=%d\n", string_split_consecutive());
  printf("string_split_consecutive_empty()=%d\n", string_split_consecutive_empty());
  printf("string_split_leading()=%d\n", string_split_leading());
  printf("string_split_trailing()=%d\n", string_split_trailing());
  printf("string_split_multi_sep()=%d\n", string_split_multi_sep());
  printf("string_split_multi_sep_piece()=%d\n", string_split_multi_sep_piece());
  printf("string_split_empty_sep()=%d\n", string_split_empty_sep());
  printf("string_split_empty_sep_first()=%d\n", string_split_empty_sep_first());
  printf("string_split_empty_sep_second()=%d\n", string_split_empty_sep_second());
  printf("string_split_empty_string()=%d\n", string_split_empty_string());
  printf("string_split_empty_no_sep()=%d\n", string_split_empty_no_sep());
  printf("string_split_empty_no_sep_first()=%d\n", string_split_empty_no_sep_first());
  printf("string_split_astral_piece()=%d\n", string_split_astral_piece());
  printf("string_trim_default()=%d\n", string_trim_default());
  printf("string_trim_whitespace()=%d\n", string_trim_whitespace());
  printf("string_trim_chars()=%d\n", string_trim_chars());
  printf("string_trim_all()=%d\n", string_trim_all());
  printf("string_trim_empty()=%d\n", string_trim_empty());
  printf("string_trim_noop()=%d\n", string_trim_noop());
  printf("string_trim_mixed()=%d\n", string_trim_mixed());
  printf("string_trim_interior()=%d\n", string_trim_interior());
  printf("string_trim_chars_empty()=%d\n", string_trim_chars_empty());
  printf("string_to_lower_len()=%d\n", string_to_lower_len());
  printf("string_to_lower_contains()=%d\n", string_to_lower_contains());
  printf("string_to_lower_mixed()=%d\n", string_to_lower_mixed());
  printf("string_to_lower_noop()=%d\n", string_to_lower_noop());
  printf("string_to_lower_astral()=%d\n", string_to_lower_astral());
  printf("string_to_lower_astral_len()=%d\n", string_to_lower_astral_len());
  printf("string_to_lower_empty()=%d\n", string_to_lower_empty());
  printf("string_to_upper_len()=%d\n", string_to_upper_len());
  printf("string_to_upper_contains()=%d\n", string_to_upper_contains());
  printf("string_to_upper_mixed()=%d\n", string_to_upper_mixed());
  printf("string_to_upper_noop()=%d\n", string_to_upper_noop());
  printf("string_to_upper_astral()=%d\n", string_to_upper_astral());
  printf("string_to_upper_astral_len()=%d\n", string_to_upper_astral_len());
  printf("string_to_upper_empty()=%d\n", string_to_upper_empty());
  // Integer widths: wrapping two's-complement arithmetic, shift-count
  // masking, signed division truncating toward zero, unsigned division
  // and comparison through the runtime helpers.
  printf("i64_wrap_add()=%lld\n", (long long)i64_wrap_add());
  printf("i64_wrap_mul()=%lld\n", (long long)i64_wrap_mul());
  printf("i64_div_trunc()=%lld\n", (long long)i64_div_trunc());
  printf("i64_rem_sign()=%lld\n", (long long)i64_rem_sign());
  printf("i64_shl_mask()=%lld\n", (long long)i64_shl_mask());
  printf("i64_shr_arith()=%lld\n", (long long)i64_shr_arith());
  printf("i64_neg_min()=%lld\n", (long long)i64_neg_min());
  printf("i64_bitwise()=%lld\n", (long long)i64_bitwise());
  printf("i64_match()=%d\n", i64_match());
  printf("i64_aug_add()=%lld\n", (long long)i64_aug_add());
  printf("i64_array_sum()=%lld\n", (long long)i64_array_sum());
  printf("i64_array_push()=%lld\n", (long long)i64_array_push());
  printf("i64_to_string_len()=%d\n", i64_to_string_len());
  printf("uint_wrap_add()=%u\n", (unsigned)uint_wrap_add());
  printf("uint_wrap_sub()=%u\n", (unsigned)uint_wrap_sub());
  printf("uint_div_high()=%u\n", (unsigned)uint_div_high());
  printf("uint_rem_high()=%u\n", (unsigned)uint_rem_high());
  printf("uint_cmp_high()=%d\n", uint_cmp_high());
  printf("uint_shr_logical()=%u\n", (unsigned)uint_shr_logical());
  printf("uint_shl_mask()=%u\n", (unsigned)uint_shl_mask());
  printf("uint_neg()=%u\n", (unsigned)uint_neg());
  printf("uint_to_string_len()=%d\n", uint_to_string_len());
  printf("uint32_alias_add(4294967295U,1U)=%u\n",
         (unsigned)uint32_alias_add(4294967295U, 1U));
  printf("uint64_wrap_add()=%llu\n", (unsigned long long)uint64_wrap_add());
  printf("uint64_div_high()=%llu\n",
         (unsigned long long)uint64_div_high());
  printf("uint64_rem_high()=%llu\n",
         (unsigned long long)uint64_rem_high());
  printf("uint64_shr_logical()=%llu\n",
         (unsigned long long)uint64_shr_logical());
  printf("uint64_shl_mask()=%llu\n",
         (unsigned long long)uint64_shl_mask());
  printf("uint64_cmp_high()=%d\n", uint64_cmp_high());
  printf("uint64_to_string_len()=%d\n", uint64_to_string_len());
  printf("int16_wrap_add()=%d\n", int16_wrap_add());
  printf("int16_wrap_mul()=%d\n", int16_wrap_mul());
  printf("int16_lit_trunc()=%d\n", int16_lit_trunc());
  printf("int16_div()=%d\n", int16_div());
  printf("int16_shr_arith()=%d\n", int16_shr_arith());
  printf("int16_to_string_len()=%d\n", int16_to_string_len());
  printf("uint16_wrap_add()=%d\n", uint16_wrap_add());
  printf("uint16_wrap_sub()=%d\n", uint16_wrap_sub());
  printf("uint16_lit_trunc()=%d\n", uint16_lit_trunc());
  printf("uint16_shr_logical()=%d\n", uint16_shr_logical());
  printf("uint16_cmp()=%d\n", uint16_cmp());
  printf("big_counter_add()=%lld\n", (long long)big_counter_add());
  printf("big_counter_count()=%u\n", (unsigned)big_counter_count());
  printf("int32_alias(2147483647,1)=%d\n", int32_alias(2147483647, 1));
  printf("float_add(1.5,2.25)=%g\n", (double)float_add(1.5F, 2.25F));
  printf("float_ops(1.5,2.25,4,1,3)=%g\n",
         (double)float_ops(1.5F, 2.25F, 4.0F, 1.0F, 3.0F));
  printf("float_rem(5.5,2)=%g\n", (double)float_rem(5.5F, 2.0F));
  printf("float_cmp(1,2)=%d\n", float_cmp(1.0F, 2.0F));
  printf("float_cmp(2,1)=%d\n", float_cmp(2.0F, 1.0F));
  printf("float_cmp(2,2)=%d\n", float_cmp(2.0F, 2.0F));
  printf("float_neg(1.5)=%g\n", (double)float_neg(1.5F));
  printf("float_const()=%g\n", (double)float_const());
  printf("float_aug()=%g\n", (double)float_aug());
  printf("float_to_string_len(2.25)=%d\n", float_to_string_len(2.25F));
  printf("double_add(1.5,2.25)=%g\n", double_add(1.5, 2.25));
  printf("double_ops(1.5,2.25,4,1,3)=%g\n",
         double_ops(1.5, 2.25, 4.0, 1.0, 3.0));
  printf("double_rem(5.5,2)=%g\n", double_rem(5.5, 2.0));
  printf("double_cmp(2,1)=%d\n", double_cmp(2.0, 1.0));
  printf("double_cmp(1,2)=%d\n", double_cmp(1.0, 2.0));
  printf("double_cmp(2,2)=%d\n", double_cmp(2.0, 2.0));
  printf("double_neg(1.5)=%g\n", double_neg(1.5));
  printf("double_const()=%g\n", double_const());
  printf("double_aug()=%g\n", double_aug());
  printf("double_to_string_len(2.25)=%d\n", double_to_string_len(2.25));
  printf("float_array_sum()=%g\n", (double)float_array_sum());
  printf("double_array_push_sum()=%g\n", double_array_push_sum());
  {
    // Headed String inputs for the parse bindings; one C-owned
    // reference plus one for the parse call (the runtime decrefs
    // the call's fresh owned reference itself).
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    uint16_t i64min[21] = {'-', '9', '2', '2', '3', '3', '7', '2',
                           '0', '3', '6', '8', '5', '4', '7', '7',
                           '5', '8', '0', '8', 0};
    struct mb_object *s1 = (struct mb_object *)malloc(sizeof(*s1) +
                                                      sizeof(i64min));
    s1->rc = (2 << 5) | 1;
    s1->len = 20;
    memcpy(s1 + 1, i64min, sizeof(i64min));
    printf("i64_parse_min(\"-9223372036854775808\")=%lld\n",
           (long long)i64_parse_min((uint16_t *)(s1 + 1)));
    uint16_t umax[11] = {'4', '2', '9', '4', '9', '6', '7', '2', '9', '5', 0};
    struct mb_object *s2 = (struct mb_object *)malloc(sizeof(*s2) +
                                                      sizeof(umax));
    s2->rc = (2 << 5) | 1;
    s2->len = 10;
    memcpy(s2 + 1, umax, sizeof(umax));
    printf("uint_parse_max(\"4294967295\")=%u\n",
           (unsigned)uint_parse_max((uint16_t *)(s2 + 1)));
    uint16_t u64max[21] = {'1', '8', '4', '4', '6', '7', '4', '4', '0',
                           '7', '3', '7', '0', '9', '5', '5', '1', '6',
                           '1', '5', 0};
    struct mb_object *s3 = (struct mb_object *)malloc(sizeof(*s3) +
                                                      sizeof(u64max));
    s3->rc = (2 << 5) | 1;
    s3->len = 20;
    memcpy(s3 + 1, u64max, sizeof(u64max));
    printf("uint64_parse_max(\"18446744073709551615\")=%llu\n",
           (unsigned long long)uint64_parse_max((uint16_t *)(s3 + 1)));
    uint16_t dval[8] = {'2', '.', '2', '5', 0, 0, 0, 0};
    struct mb_object *s4 = (struct mb_object *)malloc(sizeof(*s4) +
                                                      sizeof(dval));
    s4->rc = (2 << 5) | 1;
    s4->len = 4;
    memcpy(s4 + 1, dval, sizeof(dval));
    printf("double_parse(\"2.25\")=%g\n",
           double_parse((uint16_t *)(s4 + 1)));
    uint16_t hexval[8] = {'0', 'x', 'f', 'f', 0, 0, 0, 0};
    struct mb_object *s5 = (struct mb_object *)malloc(sizeof(*s5) +
                                                      sizeof(hexval));
    s5->rc = (2 << 5) | 1;
    s5->len = 4;
    memcpy(s5 + 1, hexval, sizeof(hexval));
    printf("parse_int_hex(\"0xff\")=%d\n",
           parse_int_hex((uint16_t *)(s5 + 1)));
    uint16_t uscore[8] = {'1', '_', '2', '3', '4', 0, 0, 0};
    struct mb_object *s6 = (struct mb_object *)malloc(sizeof(*s6) +
                                                      sizeof(uscore));
    s6->rc = (2 << 5) | 1;
    s6->len = 5;
    memcpy(s6 + 1, uscore, sizeof(uscore));
    printf("parse_int_underscore(\"1_234\")=%d\n",
           parse_int_underscore((uint16_t *)(s6 + 1)));
    uint16_t hex64[19] = {'0', 'x', '7', 'f', 'f', 'f', 'f', 'f', 'f',
                          'f', 'f', 'f', 'f', 'f', 'f', 'f', 'f', 'f', 0};
    struct mb_object *s7 = (struct mb_object *)malloc(sizeof(*s7) +
                                                      sizeof(hex64));
    s7->rc = (2 << 5) | 1;
    s7->len = 18;
    memcpy(s7 + 1, hex64, sizeof(hex64));
    printf("parse_int64_hex(\"0x7fffffffffffffff\")=%lld\n",
           (long long)parse_int64_hex((uint16_t *)(s7 + 1)));
    uint16_t uhex[8] = {'0', 'x', 'f', 'f', 0, 0, 0, 0};
    struct mb_object *s8 = (struct mb_object *)malloc(sizeof(*s8) +
                                                      sizeof(uhex));
    s8->rc = (2 << 5) | 1;
    s8->len = 4;
    memcpy(s8 + 1, uhex, sizeof(uhex));
    printf("parse_uint_hex(\"0xff\")=%u\n",
           (unsigned)parse_uint_hex((uint16_t *)(s8 + 1)));
    uint16_t u64hex[19] = {'0', 'x', 'f', 'f', 'f', 'f', 'f', 'f', 'f',
                           'f', 'f', 'f', 'f', 'f', 'f', 'f', 'f', 'f', 0};
    struct mb_object *s9 = (struct mb_object *)malloc(sizeof(*s9) +
                                                      sizeof(u64hex));
    s9->rc = (2 << 5) | 1;
    s9->len = 18;
    memcpy(s9 + 1, u64hex, sizeof(u64hex));
    printf("parse_uint64_hex(\"0xffffffffffffffff\")=%llu\n",
           (unsigned long long)parse_uint64_hex((uint16_t *)(s9 + 1)));
    uint16_t dsc[10] = {'1', '_', '2', '3', '4', '.', '5', 0, 0, 0};
    struct mb_object *s10 = (struct mb_object *)malloc(sizeof(*s10) +
                                                       sizeof(dsc));
    s10->rc = (2 << 5) | 1;
    s10->len = 7;
    memcpy(s10 + 1, dsc, sizeof(dsc));
    printf("double_parse_underscore(\"1_234.5\")=%g\n",
           double_parse_underscore((uint16_t *)(s10 + 1)));
    free(s5);
    free(s6);
    free(s7);
    free(s8);
    free(s9);
    free(s10);
  printf("byte_wrap_add()=%d\n", byte_wrap_add());
  printf("byte_wrap_mul()=%d\n", byte_wrap_mul());
  printf("byte_wrap_sub()=%d\n", byte_wrap_sub());
  printf("byte_div()=%d\n", byte_div());
  printf("byte_rem()=%d\n", byte_rem());
  printf("byte_shl_trunc()=%d\n", byte_shl_trunc());
  printf("byte_shr_logical()=%d\n", byte_shr_logical());
  printf("byte_bitwise()=%d\n", byte_bitwise());
  printf("byte_cmp()=%d\n", byte_cmp());
  printf("byte_conv()=%d\n", byte_conv());
  printf("byte_lit_trunc()=%d\n", byte_lit_trunc());
  printf("byte_char()=%d\n", byte_char());
  printf("byte_to_string_len()=%d\n", byte_to_string_len());
  printf("byte_array_sum()=%d\n", byte_array_sum());
  printf("byte_array_push()=%d\n", byte_array_push());
  printf("byte_array_push_sum()=%d\n", byte_array_push_sum());
  printf("byte_array_append()=%d\n", byte_array_append());
  printf("byte_match()=%d\n", byte_match());
  printf("bytes_lit_length()=%d\n", bytes_lit_length());
  printf("bytes_lit_index()=%d\n", bytes_lit_index());
  printf("bytes_make_length()=%d\n", bytes_make_length());
  printf("bytes_make_index()=%d\n", bytes_make_index());
  printf("bytes_make_negative()=%d\n", bytes_make_negative());
  printf("bytes_concat_length()=%d\n", bytes_concat_length());
  printf("bytes_concat_index()=%d\n", bytes_concat_index());
  printf("bytes_from_array_length()=%d\n", bytes_from_array_length());
  printf("bytes_from_array_index()=%d\n", bytes_from_array_index());
  printf("bytes_to_array_length()=%d\n", bytes_to_array_length());
  printf("bytes_to_array_index()=%d\n", bytes_to_array_index());
  printf("string_to_bytes_length()=%d\n", string_to_bytes_length());
  printf("string_to_bytes_index()=%d\n", string_to_bytes_index());
  printf("bytes_get_some()=%d\n", bytes_get_some());
  printf("bytes_get_none()=%d\n", bytes_get_none());
  printf("bytes_lit_escape_index()=%d\n", bytes_lit_escape_index());
  printf("bytes_is_empty_empty()=%d\n", bytes_is_empty_empty());
  printf("bytes_is_empty_nonempty()=%d\n", bytes_is_empty_nonempty());
  printf("bytes_makei_length()=%d\n", bytes_makei_length());
  printf("bytes_makei_index()=%d\n", bytes_makei_index());
  printf("bytes_makei_negative()=%d\n", bytes_makei_negative());
  printf("bytes_get_view_length()=%d\n", bytes_get_view_length());
  printf("bytes_get_view_index()=%d\n", bytes_get_view_index());
  printf("bytes_get_view_none()=%d\n", bytes_get_view_none());
  printf("bytes_get_view_is_empty()=%d\n", bytes_get_view_is_empty());
  printf("bytes_subbytes_length()=%d\n", bytes_subbytes_length());
  printf("bytes_subbytes_index()=%d\n", bytes_subbytes_index());
  printf("bytes_subbytes_default_end()=%d\n", bytes_subbytes_default_end());
  printf("bytes_subbytes_empty()=%d\n", bytes_subbytes_empty());
  printf("bytes_set_readback()=%d\n", bytes_set_readback());
  printf("bytes_set_keeps_other()=%d\n", bytes_set_keeps_other());
  printf("char_ascii_code()=%d\n", char_ascii_code());
  printf("char_eacute_code()=%d\n", char_eacute_code());
  printf("char_cjk_code()=%d\n", char_cjk_code());
  printf("char_astral_code()=%d\n", char_astral_code());
  printf("char_escape_code()=%d\n", char_escape_code());
  printf("char_hex_escape_code()=%d\n", char_hex_escape_code());
  printf("char_to_uint()=%u\n", char_to_uint());
  printf("char_param_call()=%d\n", char_param_call());
  printf("char_compare()=%d\n", char_compare());
  printf("char_equality()=%d\n", char_equality());
  printf("char_match()=%d\n", char_match());
  printf("char_to_string_len_ascii()=%d\n", char_to_string_len_ascii());
  printf("char_to_string_len_bmp()=%d\n", char_to_string_len_bmp());
  printf("char_to_string_len_astral()=%d\n", char_to_string_len_astral());
  printf("char_to_string_roundtrip()=%d\n", char_to_string_roundtrip());
  printf("char_to_string_concat_len()=%d\n", char_to_string_concat_len());
  printf("char_to_bytes_len()=%d\n", char_to_bytes_len());
  printf("char_to_bytes_index()=%d\n", char_to_bytes_index());
  printf("char_to_bytes_astral_len()=%d\n", char_to_bytes_astral_len());
  printf("char_to_bytes_astral_first()=%d\n", char_to_bytes_astral_first());
  printf("char_to_bytes_astral_second()=%d\n", char_to_bytes_astral_second());
  printf("int_to_char_some()=%d\n", int_to_char_some());
  printf("int_to_char_none()=%d\n", int_to_char_none());
  printf("int_to_char_surrogate_none()=%d\n", int_to_char_surrogate_none());
  printf("uint_to_char()=%d\n", uint_to_char());
  printf("byte_to_char()=%d\n", byte_to_char());
  printf("char_array_sum()=%d\n", char_array_sum());
  printf("char_array_push()=%d\n", char_array_push());
  printf("char_array_push_sum()=%d\n", char_array_push_sum());
  printf("char_array_get_some()=%d\n", char_array_get_some());
  printf("char_array_get_none()=%d\n", char_array_get_none());
  printf("char_array_contains()=%d\n", char_array_contains());
  printf("char_array_set()=%d\n", char_array_set());

    free(s1);
    free(s2);
    free(s3);
    free(s4);
  }
  printf("array_rev_empty()=%d\n", array_rev_empty());
  printf("array_rev_single()=%d\n", array_rev_single());
  printf("array_rev_multi()=%d\n", array_rev_multi());
  printf("array_rev_keeps_source()=%d\n", array_rev_keeps_source());
  printf("array_rev_string()=%d\n", array_rev_string());
  printf("array_rev_in_place()=%d\n", array_rev_in_place());
  printf("array_rev_in_place_empty()=%d\n", array_rev_in_place_empty());
  printf("array_rev_in_place_single()=%d\n", array_rev_in_place_single());
  printf("array_sort_sorted()=%d\n", array_sort_sorted());
  printf("array_sort_descending()=%d\n", array_sort_descending());
  printf("array_sort_duplicates()=%d\n", array_sort_duplicates());
  printf("array_sort_float()=%d\n", array_sort_float());
  printf("array_sort_double()=%d\n", array_sort_double());
  printf("array_sort_uint()=%d\n", array_sort_uint());
  printf("array_sort_int64()=%lld\n", (long long)array_sort_int64());
  printf("array_sort_byte()=%d\n", array_sort_byte());
  printf("array_contains_all_true()=%d\n", array_contains_all_true());
  printf("array_contains_all_missing()=%d\n", array_contains_all_missing());
  printf("array_contains_all_empty_needles()=%d\n", array_contains_all_empty_needles());
  printf("array_contains_all_string()=%d\n", array_contains_all_string());
  printf("array_contains_all_duplicate_needle()=%d\n", array_contains_all_duplicate_needle());
  printf("array_concat_int()=%d\n", array_concat_int());
  printf("array_concat_with_empty_left()=%d\n", array_concat_with_empty_left());
  printf("array_concat_with_empty_right()=%d\n", array_concat_with_empty_right());
  printf("array_concat_string()=%d\n", array_concat_string());
  printf("array_concat_keeps_sources()=%d\n", array_concat_keeps_sources());
  printf("array_copy_int()=%d\n", array_copy_int());
  printf("array_copy_empty()=%d\n", array_copy_empty());
  printf("array_copy_independent()=%d\n", array_copy_independent());
  printf("array_copy_string()=%d\n", array_copy_string());
  printf("tuple_make_sum()=%d\n", tuple_make_sum());
  printf("tuple_field_mixed()=%d\n", tuple_field_mixed());
  printf("tuple_destructure()=%d\n", tuple_destructure());
  printf("tuple_nested_destructure()=%d\n", tuple_nested_destructure());
  printf("tuple_param_and_return()=%d\n", tuple_param_and_return());
  printf("tuple_nested_option_guard()=%d\n", tuple_nested_option_guard());
  printf("tuple_guard_multi()=%d\n", tuple_guard_multi());
  printf("tuple_nested_pattern()=%d\n", tuple_nested_pattern());
  printf("tuple_array_pattern_rest()=%d\n", tuple_array_pattern_rest());
  printf("tuple_array_pattern_tail()=%d\n", tuple_array_pattern_tail());
  printf("tuple_array_pattern_fixed()=%d\n", tuple_array_pattern_fixed());
  printf("tuple_array_pattern_mismatch()=%d\n", tuple_array_pattern_mismatch());
  printf("tuple_in_struct()=%d\n", tuple_in_struct());
  printf("tuple_in_enum()=%d\n", tuple_in_enum());
  printf("tuple_of_tuples()=%d\n", tuple_of_tuples());

  // Bitwise NOT via `.lnot()` (parser 0.4.10 has no `~` prefix):
  // full-width flip, then narrow-width truncation.
  printf("int_lnot()=%d\n", int_lnot());
  printf("int_lnot_var(0)=%d\n", int_lnot_var(0));
  printf("uint_lnot()=%u\n", uint_lnot());
  printf("int64_lnot()=%lld\n", (long long)int64_lnot());
  printf("uint64_lnot()=%llu\n", (unsigned long long)uint64_lnot());
  printf("int16_lnot()=%d\n", int16_lnot());
  printf("uint16_lnot()=%d\n", uint16_lnot());
  printf("byte_lnot()=%d\n", byte_lnot());
  // Shift masking and signed/unsigned right shifts.
  printf("int_shl_mask()=%d\n", int_shl_mask());
  printf("int_shr_arith()=%d\n", int_shr_arith());
  printf("uint_shr_mask()=%u\n", uint_shr_mask());
  printf("int_bitwise()=%d\n", int_bitwise());
  // String comparisons: core shortlex order on UTF-16 code units.
  printf("string_cmp_shortlex()=%d\n", string_cmp_shortlex());
  printf("string_cmp_prefix()=%d\n", string_cmp_prefix());
  printf("string_cmp_empty()=%d\n", string_cmp_empty());
  printf("string_cmp_unicode()=%d\n", string_cmp_unicode());
  printf("string_concat_empty()=%d\n", string_concat_empty());
  printf("string_eq_unicode()=%d\n", string_eq_unicode());
  printf("chain_nested()=%d\n", chain_nested());
  printf("hashmap_int_get_hit()=%d\n", hashmap_int_get_hit());
  printf("hashmap_int_get_miss()=%d\n", hashmap_int_get_miss());
  printf("hashmap_int_upsert()=%d\n", hashmap_int_upsert());
  printf("hashmap_int_upsert_value()=%d\n", hashmap_int_upsert_value());
  printf("hashmap_int_length()=%d\n", hashmap_int_length());
  printf("hashmap_int_remove()=%d\n", hashmap_int_remove());
  printf("hashmap_int_remove_then_get()=%d\n", hashmap_int_remove_then_get());
  printf("hashmap_int_contains()=%d\n", hashmap_int_contains());
  printf("hashmap_string_get()=%d\n", hashmap_string_get());
  printf("hashmap_string_get_miss()=%d\n", hashmap_string_get_miss());
  printf("hashmap_string_value()=%d\n", hashmap_string_value());
  printf("hashmap_string_remove()=%d\n", hashmap_string_remove());
  printf("hashmap_seeded()=%d\n", hashmap_seeded());
  printf("hashset_int_dedup()=%d\n", hashset_int_dedup());
  printf("hashset_int_contains()=%d\n", hashset_int_contains());
  printf("hashset_int_remove()=%d\n", hashset_int_remove());
  printf("hashset_int_to_array()=%d\n", hashset_int_to_array());
  printf("hashset_string()=%d\n", hashset_string());
  printf("hashmap_clear_length()=%d\n", hashmap_clear_length());
  printf("hashmap_clear_then_get()=%d\n", hashmap_clear_then_get());
  printf("hashmap_is_empty()=%d\n", hashmap_is_empty());
  printf("hashset_clear_is_empty()=%d\n", hashset_clear_is_empty());
  printf("hashmap_get_or_default_hit()=%d\n", hashmap_get_or_default_hit());
  printf("hashmap_get_or_default_miss()=%d\n", hashmap_get_or_default_miss());
  printf("hashmap_update_insert()=%d\n", hashmap_update_insert());
  printf("hashmap_update_existing()=%d\n", hashmap_update_existing());
  printf("hashmap_update_remove()=%d\n", hashmap_update_remove());
  printf("hashmap_remove_and_get()=%d\n", hashmap_remove_and_get());
  printf("hashmap_remove_and_get_miss()=%d\n", hashmap_remove_and_get_miss());
  printf("hashmap_copy_independent()=%d\n", hashmap_copy_independent());
  printf("hashset_copy_independent()=%d\n", hashset_copy_independent());
  printf("hashmap_keys_collect()=%d\n", hashmap_keys_collect());
  printf("hashmap_values_collect()=%d\n", hashmap_values_collect());
  printf("hashmap_iter_count()=%d\n", hashmap_iter_count());
  printf("hashset_iter_count()=%d\n", hashset_iter_count());
  printf("hashmap_iter_pairs_sum()=%d\n", hashmap_iter_pairs_sum());
  printf("iter_map_collect()=%d\n", iter_map_collect());
  printf("iter_filter_length()=%d\n", iter_filter_length());
  printf("iter_range_collect()=%d\n", iter_range_collect());
  printf("iter_chain_map_filter()=%d\n", iter_chain_map_filter());
  printf("iter_range_inclusive_collect()=%d\n", iter_range_inclusive_collect());
  printf("iter_range_reverse_collect()=%d\n", iter_range_reverse_collect());
  printf("iter_empty_collect()=%d\n", iter_empty_collect());
  printf("iter_take_collect()=%d\n", iter_take_collect());
  printf("iter_take_over_length()=%d\n", iter_take_over_length());
  printf("iter_take_zero()=%d\n", iter_take_zero());
  printf("iter_drop_collect()=%d\n", iter_drop_collect());
  printf("iter_drop_over_length()=%d\n", iter_drop_over_length());
  printf("iter_drop_zero()=%d\n", iter_drop_zero());
  printf("iter_zip_shorter()=%d\n", iter_zip_shorter());
  printf("iter_zip_length()=%d\n", iter_zip_length());
  printf("iter_zip_range_string()=%d\n", iter_zip_range_string());
  printf("iter_concat_collect()=%d\n", iter_concat_collect());
  printf("iter_concat_empty_first()=%d\n", iter_concat_empty_first());
  printf("iter_concat_empty_second()=%d\n", iter_concat_empty_second());
  printf("iter_find_first_hit()=%d\n", iter_find_first_hit());
  printf("iter_find_first_miss()=%d\n", iter_find_first_miss());
  printf("iter_any_true()=%d\n", iter_any_true());
  printf("iter_any_false()=%d\n", iter_any_false());
  printf("iter_any_short_circuit()=%d\n", iter_any_short_circuit());
  printf("iter_all_true()=%d\n", iter_all_true());
  printf("iter_all_short_circuit()=%d\n", iter_all_short_circuit());
  printf("iter_fold_sum()=%d\n", iter_fold_sum());
  printf("iter_fold_empty_init()=%d\n", iter_fold_empty_init());
  printf("iter_fold_product()=%d\n", iter_fold_product());
  printf("iter_fold_string_concat()=%d\n", iter_fold_string_concat());
  printf("iter_take_map_chain()=%d\n", iter_take_map_chain());
  printf("iter_drop_filter_chain()=%d\n", iter_drop_filter_chain());
  printf("iter_zip_take_chain()=%d\n", iter_zip_take_chain());
  printf("string_iter_ascii_collect()=%d\n", string_iter_ascii_collect());
  printf("string_iter_count_multibyte()=%d\n", string_iter_count_multibyte());
  printf("string_iter_emoji_count()=%d\n", string_iter_emoji_count());
  printf("string_iter_emoji_codepoint()=%d\n", string_iter_emoji_codepoint());
  printf("string_iter_multibyte_codepoints()=%d\n", string_iter_multibyte_codepoints());
  printf("string_iter_filter()=%d\n", string_iter_filter());
  printf("string_iter_map_ints()=%d\n", string_iter_map_ints());
  printf("string_iter_take()=%d\n", string_iter_take());
  printf("string_iter_drop()=%d\n", string_iter_drop());
  printf("string_iter_fold()=%d\n", string_iter_fold());
  printf("string_iter_find_first()=%d\n", string_iter_find_first());
  printf("string_iter_empty()=%d\n", string_iter_empty());
  printf("string_iter_let_mut()=%d\n", string_iter_let_mut());
  printf("string_iter_concat()=%d\n", string_iter_concat());
  {
    // Hand-built String objects (payload follows the 8-byte header);
    // each frontend call drops its parameters, so grant one
    // reference per call plus one C-owned reference.
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    uint16_t aa[3] = {'a', 'a', 0};
    uint16_t ab[3] = {'a', 'b', 0};
    uint16_t aaa[4] = {'a', 'a', 'a', 0};
    uint16_t b[2] = {'b', 0};
    struct mb_object *o1 = (struct mb_object *)malloc(sizeof(*o1) +
                                                       sizeof(aa));
    struct mb_object *o2 = (struct mb_object *)malloc(sizeof(*o2) +
                                                       sizeof(ab));
    struct mb_object *o3 = (struct mb_object *)malloc(sizeof(*o3) +
                                                       sizeof(aaa));
    struct mb_object *o4 = (struct mb_object *)malloc(sizeof(*o4) +
                                                       sizeof(b));
    // o1 is passed to four calls (three comparisons + one concat),
    // o2 to two, o3/o4 to one each; grant one reference per call
    // plus one C-owned reference (each frontend call drops its
    // parameters once, as in the string_length block above).
    o1->rc = (5 << 5) | 1;
    o1->len = 2;
    memcpy(o1 + 1, aa, sizeof(aa));
    o2->rc = (3 << 5) | 1;
    o2->len = 2;
    memcpy(o2 + 1, ab, sizeof(ab));
    o3->rc = (2 << 5) | 1;
    o3->len = 3;
    memcpy(o3 + 1, aaa, sizeof(aaa));
    o4->rc = (2 << 5) | 1;
    o4->len = 1;
    memcpy(o4 + 1, b, sizeof(b));
    // Shortlex: "aa" < "ab" (same length, second unit decides);
    // "aa" < "aaa" (shorter first); "aa" > "b" (shorter first).
    printf("string_cmp_params(aa,ab)=%d\n",
           string_cmp_params((uint16_t *)(o1 + 1), (uint16_t *)(o2 + 1)));
    printf("string_cmp_params(aa,aaa)=%d\n",
           string_cmp_params((uint16_t *)(o1 + 1), (uint16_t *)(o3 + 1)));
    printf("string_cmp_params(aa,b)=%d\n",
           string_cmp_params((uint16_t *)(o1 + 1), (uint16_t *)(o4 + 1)));
    printf("string_concat_params(aa,ab)=%d\n",
           string_concat_params((uint16_t *)(o1 + 1), (uint16_t *)(o2 + 1)));
    free(o1);
    free(o2);
    free(o3);
    free(o4);
  }

  printf("fixedarray_int_literal()=%d\n", fixedarray_int_literal());
  printf("fixedarray_string_length()=%d\n", fixedarray_string_length());
  printf("fixedarray_make()=%d\n", fixedarray_make());
  printf("fixedarray_makei()=%d\n", fixedarray_makei());
  printf("fixedarray_make_empty()=%d\n", fixedarray_make_empty());
  printf("fixedarray_from_array()=%d\n", fixedarray_from_array());
  printf("fixedarray_from_view()=%d\n", fixedarray_from_view());
  printf("fixedarray_from_fixed_array()=%d\n", fixedarray_from_fixed_array());
  printf("fixedarray_get()=%d\n", fixedarray_get());
  printf("fixedarray_get_none()=%d\n", fixedarray_get_none());
  printf("fixedarray_contains()=%d\n", fixedarray_contains());
  printf("fixedarray_is_empty()=%d\n", fixedarray_is_empty());
  printf("fixedarray_view()=%d\n", fixedarray_view());
  printf("fixedarray_set()=%d\n", fixedarray_set());
  printf("block_break_skip()=%d\n", block_break_skip());
  printf("block_break_mut()=%d\n", block_break_mut());
  printf("nested_block_break()=%d\n", nested_block_break());
  printf("loop_block_break(5)=%d\n", loop_block_break(5));
  printf("block_continue_loop(4)=%d\n", block_continue_loop(4));
  printf("valued_block_two(true, false)=%d\n", valued_block_two(1, 0));
  printf("valued_block_two(false, true)=%d\n", valued_block_two(0, 1));
  printf("valued_block_two(false, false)=%d\n", valued_block_two(0, 0));
  printf("valued_block_mixed(true)=%d\n", valued_block_mixed(1));
  printf("valued_block_mixed(false)=%d\n", valued_block_mixed(0));
  printf("valued_block_string(true)=%d\n", valued_block_string(1));
  printf("valued_block_string(false)=%d\n", valued_block_string(0));
  printf("valued_block_array(true)=%d\n", valued_block_array(1));
  printf("valued_block_array(false)=%d\n", valued_block_array(0));
  printf("while_valued(10)=%d\n", while_valued(10));
  printf("while_valued(2)=%d\n", while_valued(2));
  printf("for_valued(10)=%d\n", for_valued(10));
  printf("for_valued(1)=%d\n", for_valued(1));
  printf("range_valued(10)=%d\n", range_valued(10));
  printf("range_valued(2)=%d\n", range_valued(2));
  {
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    int32_t data[5] = {1, 2, 3, 4, 5};
    struct mb_object *arr = (struct mb_object *)malloc(sizeof(*arr) +
                                                       sizeof(data));
    // Ownership transfer: the frontend call drops the parameter, so
    // grant one reference for the call plus one C-owned reference.
    arr->rc = (2 << 5) | 1;
    arr->len = 5;
    memcpy(arr + 1, data, sizeof(data));
    printf("array_valued(5 elems)=%d\n", array_valued((int32_t *)(arr + 1)));
    free(arr);
  }
  printf("while_valued_string(10)=%d\n", while_valued_string(10));
  printf("while_valued_string(1)=%d\n", while_valued_string(1));
  printf("grade(-1)=%d\n", grade(-1));
  printf("grade(0)=%d\n", grade(0));
  printf("grade(59)=%d\n", grade(59));
  printf("grade(60)=%d\n", grade(60));
  printf("grade(79)=%d\n", grade(79));
  printf("grade(80)=%d\n", grade(80));
  printf("grade(100)=%d\n", grade(100));
  printf("grade(101)=%d\n", grade(101));
  printf("rev_range(9)=%d\n", rev_range(9));
  printf("rev_range(10)=%d\n", rev_range(10));
  printf("rev_range(19)=%d\n", rev_range(19));
  printf("rev_range(20)=%d\n", rev_range(20));
  printf("rev_range(21)=%d\n", rev_range(21));
  printf("oddish(1)=%d\n", oddish(1));
  printf("oddish(2)=%d\n", oddish(2));
  printf("oddish(3)=%d\n", oddish(3));
  printf("oddish(5)=%d\n", oddish(5));
  printf("oddish(6)=%d\n", oddish(6));
  printf("or_range(3)=%d\n", or_range(3));
  printf("or_range(5)=%d\n", or_range(5));
  printf("or_range(12)=%d\n", or_range(12));
  printf("or_range(15)=%d\n", or_range(15));
  printf("range64(9)=%d\n", range64(9));
  printf("range64(10)=%d\n", range64(10));
  printf("range64(20)=%d\n", range64(20));
  printf("range64(21)=%d\n", range64(21));
  {
    // Hand-built String objects (payload follows the 8-byte header);
    // each frontend call drops its parameter once, so grant one
    // reference per call plus one C-owned reference, as in the
    // string_cmp_params block above.
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    uint16_t hello[6] = {'h', 'e', 'l', 'l', 'o', 0};
    uint16_t hell[5] = {'h', 'e', 'l', 'l', 0};
    uint16_t bye[4] = {'b', 'y', 'e', 0};
    uint16_t goodbye[8] = {'g', 'o', 'o', 'd', 'b', 'y', 'e', 0};
    uint16_t zed[2] = {'z', 0};
    struct mb_object *o1 = (struct mb_object *)malloc(sizeof(*o1) +
                                                       sizeof(hello));
    struct mb_object *o2 = (struct mb_object *)malloc(sizeof(*o2) +
                                                       sizeof(hell));
    struct mb_object *o3 = (struct mb_object *)malloc(sizeof(*o3) +
                                                       sizeof(bye));
    struct mb_object *o4 = (struct mb_object *)malloc(sizeof(*o4) +
                                                       sizeof(goodbye));
    struct mb_object *o5 = (struct mb_object *)malloc(sizeof(*o5) +
                                                       sizeof(zed));
    o1->rc = (2 << 5) | 1;
    o1->len = 5;
    memcpy(o1 + 1, hello, sizeof(hello));
    o2->rc = (2 << 5) | 1;
    o2->len = 4;
    memcpy(o2 + 1, hell, sizeof(hell));
    o3->rc = (2 << 5) | 1;
    o3->len = 3;
    memcpy(o3 + 1, bye, sizeof(bye));
    o4->rc = (2 << 5) | 1;
    o4->len = 7;
    memcpy(o4 + 1, goodbye, sizeof(goodbye));
    o5->rc = (2 << 5) | 1;
    o5->len = 1;
    memcpy(o5 + 1, zed, sizeof(zed));
    printf("greet(hello)=%d\n", greet((uint16_t *)(o1 + 1)));
    printf("greet(hell)=%d\n", greet((uint16_t *)(o2 + 1)));
    printf("greet(bye)=%d\n", greet((uint16_t *)(o3 + 1)));
    printf("greet(goodbye)=%d\n", greet((uint16_t *)(o4 + 1)));
    printf("greet(z)=%d\n", greet((uint16_t *)(o5 + 1)));
    free(o1);
    free(o2);
    free(o3);
    free(o4);
    free(o5);
  }
  {
    // `raise` / `try` acceptance: hand-built String objects, one
    // reference per call plus one C-owned reference (the frontend
    // decref's its parameter exactly once, success or failure).
    struct mb_object {
      int32_t rc;
      uint32_t len;
    };
    struct {
      const char *text;
      uint16_t buf[32];
    } cases[] = {
      { "42", { 0 } },
      { "0x2a", { 0 } },
      { "0b101", { 0 } },
      { "-7", { 0 } },
      { "abc", { 0 } },
      { "", { 0 } },
      { "2147483648", { 0 } },
      { "12_34", { 0 } },
      { "1.5", { 0 } },
      { "-2.25", { 0 } },
      { "notanumber", { 0 } },
      { "0xFF", { 0 } },
      { "3.5", { 0 } },
    };
    int n_cases = (int)(sizeof(cases) / sizeof(cases[0]));
    for (int k = 0; k < n_cases; k++) {
      const char *text = cases[k].text;
      size_t len = strlen(text);
      for (size_t j = 0; j < len; j++) {
        cases[k].buf[j] = (uint16_t)(unsigned char)text[j];
      }
      cases[k].buf[len] = 0;
      struct mb_object *o = (struct mb_object *)malloc(sizeof(*o) +
                                                       sizeof(cases[k].buf));
      // Six calls, each decref'ing twice (the `*_try` runtime entry
      // and the parameter drop), plus one C-owned reference.
      o->rc = (13 << 5) | 1;
      o->len = (uint32_t)len;
      memcpy(o + 1, cases[k].buf, sizeof(cases[k].buf));
      uint16_t *s = (uint16_t *)(o + 1);
      printf("parse_int_or(%s,-1)=%d\n", text, parse_int_or(s, -1));
      printf("parse_int_or_msg(%s,10)=%d\n", text, parse_int_or_msg(s, 10));
      printf("parse_int64_or(%s)=%lld\n", text,
             (long long)parse_int64_or(s));
      printf("parse_uint_or(%s)=%u\n", text, parse_uint_or(s));
      printf("parse_double_or(%s)=%g\n", text, parse_double_or(s));
      printf("nested_parse(%s)=%d\n", text, nested_parse(s));
      free(o);
    }
  }
  printf("maybe_fail_or(0,10)=%d\n", maybe_fail_or(0, 10));
  printf("maybe_fail_or(3,10)=%d\n", maybe_fail_or(3, 10));
  printf("maybe_fail_or(-2,10)=%d\n", maybe_fail_or(-2, 10));
  printf("loop_raise(2)=%d\n", loop_raise(2));
  printf("loop_raise(3)=%d\n", loop_raise(3));
  printf("loop_raise(10)=%d\n", loop_raise(10));
  printf("try_break(0)=%d\n", try_break(0));
  printf("try_break(1)=%d\n", try_break(1));
  printf("try_break(10)=%d\n", try_break(10));
  printf("try_return(0)=%d\n", try_return(0));
  printf("try_return(1)=%d\n", try_return(1));
  // Reclaim any cycle whose last external reference was dropped
  // after the final allocation-triggered collection.
  mb_flush_cycles();
  printf("mb_live_count()=%lld\n", (long long)mb_live_count());
  return 0;
}
