fn main() {
    ros_build::app_resources("app.svg", "Notepad", "reimaginedos_notepad.exe");
    let cfg = slint_build::CompilerConfiguration::new().with_style("material-dark".into());
    slint_build::compile_with_config("ui/notepad.slint", cfg).expect("slint");
}
