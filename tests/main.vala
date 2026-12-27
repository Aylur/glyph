void main(string[] args) {
    Test.init(ref args);
    add_input_tests();
    add_headless_tests();
    add_text_tests();
    add_pick_tests();
    Test.run();
}
