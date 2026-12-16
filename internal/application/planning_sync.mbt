///|
fn cache_directory(
  project : @path.PathValue,
) -> @path.PathValue raise ApplicationError {
  let relative = @path.PathValue::new(".justcache", project.flavor()) catch {
    error => raise Path(error)
  }
  project.join(relative) catch {
    error => raise Path(error)
  }
}

///|
fn project_supports_pure_sync_globals(
  project : @semantic.ProjectCompilation,
  arguments : @cli.CliArguments,
) -> Bool {
  guard project.module_paths().length() == 1 else { return false }
  guard project.module_paths().get(0) is Some(path) else { return false }
  guard project.module_compilation(path) is Some(compilation) else {
    return false
  }
  if !compilation.function_names().is_empty() {
    return false
  }
  for
    name in [
      "dotenv-command", "dotenv-filename", "dotenv-load", "dotenv-override", "dotenv-path",
      "dotenv-required",
    ] {
    if compilation.settings().has(name) {
      return false
    }
  }
  if !arguments.values("dotenv-command").is_empty() ||
    !arguments.values("dotenv-filename").is_empty() ||
    !arguments.values("dotenv-path").is_empty() {
    return false
  }
  for name in compilation.variable_names() {
    guard compilation.variable(name) is Some(assignment) else { return false }
    if @evaluator.expression_requires_async_path(assignment.value()) {
      return false
    }
  }
  for name in compilation.settings().names() {
    match compilation.settings().get(name) {
      Some(Expression(expression)) if @evaluator.expression_requires_async_path(
          expression,
        ) => return false
      _ => ()
    }
  }
  true
}

///|
fn project_module_base(
  project : @semantic.ProjectCompilation,
  directories : @workdir.WorkingDirectoryModel,
  path : @modulepath.ModulePath,
) -> @path.PathValue raise ApplicationError {
  if path.is_root() {
    directories.module_directory()
  } else {
    match project.directory(path) {
      Some(directory) => directory
      None => raise Query("unknown module `" + path.as_string() + "`")
    }
  }
}

///|
fn project_module_cwd(
  project : @semantic.ProjectCompilation,
  directories : @workdir.WorkingDirectoryModel,
  path : @modulepath.ModulePath,
  setting : String?,
  no_cd : Bool,
) -> @path.PathValue raise ApplicationError {
  if no_cd {
    return directories.invocation_directory()
  }
  let base = project_module_base(project, directories, path)
  match setting {
    None => base
    Some(value) => {
      let relative = @path.PathValue::new(value, base.flavor()) catch {
        error => raise Path(error)
      }
      base.join(relative) catch {
        error => raise Path(error)
      }
    }
  }
}

///|
fn project_evaluation_context(
  project : @semantic.ProjectCompilation,
  path : @modulepath.ModulePath,
  cwd : @path.PathValue,
  directories : @workdir.WorkingDirectoryModel,
  arguments : @cli.CliArguments,
  invocation_directory : @path.PathValue,
  environment? : Array[(String, String)],
  non_unicode_env~ : Map[String, Bytes],
  dotenv~ : ArrayView[(String, String)],
  platform? : @host.PlatformInfo,
) -> @evaluator.EvaluationContext {
  fn environment_value(
    entries : ArrayView[(String, String)],
    name : String,
  ) -> String? {
    for entry in entries {
      if entry.0 == name {
        return Some(entry.1)
      }
    }
    None
  }
  fn environment_path(
    entries : ArrayView[(String, String)],
    name : String,
    flavor : @path.PathFlavor,
  ) -> @path.PathValue? {
    match environment_value(entries, name) {
      Some(value) if !value.is_empty() =>
        Some(@path.PathValue::new(value, flavor)) catch {
          _ => None
        }
      _ => None
    }
  }
  fn child_path(parent : @path.PathValue?, child : String) -> @path.PathValue? {
    guard parent is Some(parent) else { return None }
    let relative = @path.PathValue::new(child, parent.flavor()) catch {
      _ => return None
    }
    Some(parent.join(relative)) catch {
      _ => None
    }
  }
  let entries = environment.unwrap_or([])
  // Dotenv has already resolved precedence. A valid override can even have
  // the same text as the lossy rendering of the inherited value.
  let invalid = non_unicode_env.copy()
  for entry in dotenv {
    invalid.remove(entry.0)
  }
  let home = environment_path(entries, "HOME", cwd.flavor())
  let windows = platform
    .map(fn(value) { value.operating_system() == Windows })
    .unwrap_or(false)
  let macos = platform is Some(info) && info.operating_system() == Macos
  // Directory builtins must report invalid bytes only if the selected path
  // uses them. An absolute XDG override can make an invalid HOME irrelevant.
  let non_unicode_directories : Set[String] = Set([])
  if invalid.contains("HOME") {
    non_unicode_directories.insert("home")
  }
  fn unix_directory(
    label : String,
    variable : String,
    home_suffix : String?,
  ) -> @path.PathValue? {
    if !macos &&
      environment_path(entries, variable, cwd.flavor()) is Some(path) &&
      path.is_absolute() {
      if invalid.contains(variable) {
        non_unicode_directories.insert(label)
      }
      return Some(path)
    }
    guard home_suffix is Some(suffix) else { return None }
    if invalid.contains("HOME") {
      non_unicode_directories.insert(label)
    }
    child_path(home, suffix)
  }
  let windows_appdata = environment_path(entries, "APPDATA", cwd.flavor())
  let windows_local_appdata = environment_path(
    entries,
    "LOCALAPPDATA",
    cwd.flavor(),
  )
  let config = if windows {
    windows_appdata
  } else {
    unix_directory(
      "config",
      "XDG_CONFIG_HOME",
      Some(if macos { "Library/Application Support" } else { ".config" }),
    )
  }
  let data = if windows {
    match windows_appdata {
      Some(_) => windows_appdata
      None => windows_local_appdata
    }
  } else {
    unix_directory(
      "data",
      "XDG_DATA_HOME",
      Some(if macos { "Library/Application Support" } else { ".local/share" }),
    )
  }
  let cache = if windows {
    windows_local_appdata
  } else {
    unix_directory(
      "cache",
      "XDG_CACHE_HOME",
      Some(if macos { "Library/Caches" } else { ".cache" }),
    )
  }
  let runtime = unix_directory("runtime", "XDG_RUNTIME_DIR", None)
  let executable = match platform {
    Some(platform) =>
      match platform.executable() {
        Some(value) =>
          Some(@path.PathValue::new(value, cwd.flavor())) catch {
            _ => None
          }
        None => None
      }
    None => None
  }
  let executable_directory = match platform {
    Some(info) if info.operating_system() == Linux =>
      unix_directory("executable", "XDG_BIN_HOME", Some(".local/bin"))
    _ => None
  }
  let (pid, num_cpus) = match platform {
    Some(value) => (value.pid(), value.num_cpus())
    None => (None, None)
  }
  let module_name = if path.is_root() {
    None
  } else {
    path.components().last().map(fn(value) { value })
  }
  @evaluator.EvaluationContext::new(
    cwd~,
    module_name?,
    justfile?=directories.justfile(),
    source_file?=project.source_file(path),
    source_files=project.source_files(path),
    module_file?=project.source_file(path),
    module_path=path.as_string(),
    executable?,
    executable_directory?,
    invocation_directory~,
    invocation_directory_native=directories.invocation_directory(),
    home_directory?=home,
    config_directory?=config,
    config_local_directory?=if windows { windows_local_appdata } else { config },
    data_directory?=data,
    data_local_directory?=if windows { windows_local_appdata } else { data },
    cache_directory?=cache,
    runtime_directory?=runtime,
    non_unicode_directories~,
    pid?,
    num_cpus?,
    num_jobs?=arguments.jobs(),
    color_mode?=arguments.value("color"),
    command_color?=arguments.value("command-color"),
    lists=project.module_compilation(path).unwrap().settings().bool("lists"),
    utc_offset_seconds?=match environment_value(entries, "TZ") {
      Some("UTC") | Some("GMT") | Some("Etc/UTC") | Some("UTC0") => Some(0)
      _ => None
    },
    environment?,
    non_unicode_env=invalid,
    process_environment?=environment,
  )
}
