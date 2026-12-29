void main(string[] args) {
    Test.init(ref args);
    add_input_tests();
    add_headless_tests();
    add_text_tests();
    add_pick_tests();
    add_event_tests();
    add_focus_tests();
    add_editing_tests();
    add_color_tests();
    add_styling_tests();
    add_frame_tests();
    add_animation_tests();
    add_inline_tests();
    add_print_tests();
    add_application_tests();
    add_widget_tests();
    add_layout_tests();
    add_list_tests();
    Test.run();
}
