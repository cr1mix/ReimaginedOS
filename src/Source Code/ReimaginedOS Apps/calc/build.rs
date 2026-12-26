fn main() {
    ros_build::app_resources("app.svg", "Calculator", "reimaginedos_calc.exe");
    let cfg = slint_build::CompilerConfiguration::new().with_style("material-dark".into());
    slint_build::compile_with_config("ui/calc.slint", cfg).expect("slint");
}
