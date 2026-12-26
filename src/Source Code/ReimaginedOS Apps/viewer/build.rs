fn main() {
    ros_build::app_resources("app.svg", "Image Viewer", "reimaginedos_viewer.exe");
    let cfg = slint_build::CompilerConfiguration::new().with_style("material-dark".into());
    slint_build::compile_with_config("ui/viewer.slint", cfg).expect("slint");
}
