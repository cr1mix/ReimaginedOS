fn main() {
    ros_build::app_resources("app.svg", "Task Manager", "reimaginedos_taskmgr.exe");
    let cfg = slint_build::CompilerConfiguration::new().with_style("material-dark".into());
    slint_build::compile_with_config("ui/taskmgr.slint", cfg).expect("slint");
}
