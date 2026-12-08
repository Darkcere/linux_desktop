mod wallpapers;
mod watch;

use std::collections::{HashMap, HashSet};
use std::env;
use std::fs;
use std::io::{self, Write};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use watch::Watcher;

struct App {
    name: String,
    command_args: Vec<String>,
    icon: String,
    working_directory: String,
    terminal: bool,
}

fn home_path(suffix: &str) -> PathBuf {
    PathBuf::from(env::var("HOME").unwrap_or_default()).join(suffix)
}

fn directory_entries(directory: &Path) -> Vec<PathBuf> {
    let mut files = fs::read_dir(directory)
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path())
        .collect::<Vec<_>>();
    files.sort();
    files
}

fn is_icon_file(path: &Path) -> bool {
    matches!(
        path.extension().and_then(|ext| ext.to_str()),
        Some("png" | "svg" | "xpm")
    )
}

fn split_exec(command: &str) -> Vec<String> {
    let mut args = Vec::new();
    let mut current = String::new();
    let mut quote = None;
    let mut escaped = false;

    for character in command.chars() {
        if escaped {
            current.push(character);
            escaped = false;
        } else if character == '\\' {
            escaped = true;
        } else if quote.is_some_and(|value| value == character) {
            quote = None;
        } else if quote.is_none() && (character == '\'' || character == '"') {
            quote = Some(character);
        } else if quote.is_none() && character.is_whitespace() {
            if !current.is_empty() {
                args.push(std::mem::take(&mut current));
            }
        } else {
            current.push(character);
        }
    }

    if escaped {
        current.push('\\');
    }
    if !current.is_empty() {
        args.push(current);
    }

    args.into_iter()
        .filter(|arg| {
            !(arg.len() == 2
                && arg.starts_with('%')
                && "fFuUdDnNickvm%".contains(arg.chars().nth(1).unwrap_or_default()))
        })
        .collect()
}

fn parse_desktop_file(path: &Path) -> Option<App> {
    let contents = fs::read_to_string(path).ok()?;
    let mut name = String::new();
    let mut exec = String::new();
    let mut icon = String::new();
    let mut working_directory = String::new();
    let mut nodisplay = false;
    let mut terminal = false;

    for line in contents.lines() {
        if line.starts_with("Name=") && name.is_empty() {
            name = line[5..].trim().replace('"', "");
        } else if line.starts_with("Exec=") && exec.is_empty() {
            exec = line[5..].trim().to_string();
        } else if line.starts_with("Icon=") && icon.is_empty() {
            icon = line[5..].trim().replace('"', "");
        } else if line.starts_with("Path=") && working_directory.is_empty() {
            working_directory = line[5..].trim().replace('"', "");
        } else if line.starts_with("NoDisplay=") && line[10..].trim().eq_ignore_ascii_case("true") {
            nodisplay = true;
        } else if line.starts_with("Terminal=") && line[9..].trim().eq_ignore_ascii_case("true") {
            terminal = true;
        }
    }

    let command_args = split_exec(&exec);
    if name.is_empty() || command_args.is_empty() || nodisplay {
        return None;
    }

    Some(App {
        name,
        command_args,
        icon,
        working_directory,
        terminal,
    })
}

fn json_escape(value: &str) -> String {
    value
        .chars()
        .flat_map(|character| match character {
            '"' => "\\\"".chars().collect::<Vec<_>>(),
            '\\' => "\\\\".chars().collect(),
            '\n' => "\\n".chars().collect(),
            '\r' => "\\r".chars().collect(),
            '\t' => "\\t".chars().collect(),
            character if character.is_control() => {
                format!("\\u{:04x}", character as u32).chars().collect()
            }
            character => vec![character],
        })
        .collect()
}

fn json_string(value: &str) -> String {
    format!("\"{}\"", json_escape(value))
}

fn data_roots() -> Vec<PathBuf> {
    let data_home = env::var_os("XDG_DATA_HOME")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home_path(".local/share"));
    let system_data = env::var_os("XDG_DATA_DIRS")
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    let mut roots = vec![data_home, home_path(".local/share")];
    roots.extend(env::split_paths(&system_data).filter(|path| path.is_absolute()));
    roots.extend([
        home_path(".local/share/flatpak/exports/share"),
        PathBuf::from("/var/lib/flatpak/exports/share"),
        PathBuf::from("/usr/share"),
    ]);
    let mut seen = HashSet::new();
    roots.retain(|root| seen.insert(root.clone()));
    roots
}

fn desktop_directories(roots: &[PathBuf]) -> Vec<PathBuf> {
    let mut directories = vec![
        PathBuf::from("/usr/share/applications"),
        home_path(".local/share/applications"),
        PathBuf::from("/var/lib/flatpak/exports/share/applications"),
        home_path(".local/share/flatpak/exports/share/applications"),
    ];
    directories.extend(roots.iter().map(|root| root.join("applications")));
    directories.push(home_path("Desktop"));
    let mut seen = HashSet::new();
    directories.retain(|root| seen.insert(root.clone()));
    directories
}

fn add_icon_dir(
    index: &mut HashMap<String, (u32, PathBuf)>,
    dir: &Path,
    distance: u32,
    watcher: Option<&Watcher>,
) {
    if let Some(watcher) = watcher {
        watcher.add(dir);
    }
    for path in directory_entries(dir) {
        if !is_icon_file(&path) || !path.is_file() {
            continue;
        }
        if let Some(name) = path.file_stem().and_then(|name| name.to_str()) {
            if index.get(name).is_none_or(|(best, _)| distance < *best) {
                index.insert(name.to_string(), (distance, path));
            }
        }
    }
}

fn icon_index(roots: &[PathBuf], watcher: Option<&Watcher>) -> HashMap<String, (u32, PathBuf)> {
    let mut index = HashMap::new();
    for icons in [home_path(".icons")]
        .into_iter()
        .chain(roots.iter().map(|root| root.join("icons")))
    {
        let hicolor = icons.join("hicolor");
        if let Some(watcher) = watcher {
            watcher.add(&hicolor);
        }
        for size in directory_entries(&hicolor) {
            if !size.is_dir() {
                continue;
            }
            let name = size.file_name().unwrap_or_default().to_string_lossy();
            let distance = if name == "scalable" {
                0
            } else {
                name.split('x')
                    .next()
                    .and_then(|size| size.parse::<u32>().ok())
                    .map_or(1000, |size| size.abs_diff(36))
            };
            add_icon_dir(&mut index, &size.join("apps"), distance, watcher);
        }
        add_icon_dir(&mut index, &icons, 1000, watcher);
    }
    for dir in roots.iter().map(|root| root.join("pixmaps")) {
        add_icon_dir(&mut index, &dir, 1000, watcher);
    }
    index
}

fn icon_file(
    icon: &str,
    index: &HashMap<String, (u32, PathBuf)>,
    watcher: Option<&Watcher>,
) -> (String, String) {
    let named_icon = Path::new(icon);
    let path = if named_icon.is_absolute() {
        if let Some(watcher) = watcher {
            watcher.add(named_icon);
            if let Some(parent) = named_icon.parent() {
                watcher.add(parent);
            }
        }
        named_icon
    } else {
        let name = if is_icon_file(named_icon) {
            named_icon
                .file_stem()
                .and_then(|name| name.to_str())
                .unwrap_or(icon)
        } else {
            icon
        };
        let Some((_, path)) = index.get(name) else {
            return (String::new(), String::new());
        };
        if let Some(watcher) = watcher {
            watcher.add(path);
        }
        path
    };
    let Ok(stat) = fs::metadata(path) else {
        return (String::new(), String::new());
    };
    (
        path.to_string_lossy().into_owned(),
        format!("{}-{}-{}", stat.ino(), stat.mtime(), stat.mtime_nsec()),
    )
}

fn scan(roots: &[PathBuf], watcher: Option<&Watcher>) -> String {
    let icons = icon_index(roots, watcher);
    let mut seen_names = HashSet::new();
    let mut apps = Vec::new();

    for directory in desktop_directories(roots) {
        if let Some(watcher) = watcher {
            watcher.add(&directory);
        }
        for path in directory_entries(&directory) {
            if path.extension().is_none_or(|ext| ext != "desktop") {
                continue;
            }
            if let Some(watcher) = watcher {
                watcher.add(&path);
            }
            if let Some(app) = parse_desktop_file(&path) {
                if seen_names.insert(app.name.clone()) {
                    apps.push(app);
                }
            }
        }
    }

    let output = apps
        .iter()
        .map(|app| {
            let command = app.command_args.iter().map(|arg| json_string(arg)).collect::<Vec<_>>().join(",");
            let (icon_path, icon_version) = icon_file(&app.icon, &icons, watcher);
            format!(
                "{{\"name\":{},\"command\":{},\"commandArgs\":[{}],\"icon\":{},\"iconFile\":{},\"iconVersion\":{},\"workingDirectory\":{},\"terminal\":{}}}",
                json_string(&app.name),
                json_string(&app.command_args.join(" ")),
                command,
                json_string(&app.icon),
                json_string(&icon_path),
                json_string(&icon_version),
                json_string(&app.working_directory),
                app.terminal
            )
        })
        .collect::<Vec<_>>()
        .join(",");

    format!("[{}]", output)
}

fn main() -> io::Result<()> {
    let mut arguments = env::args_os().skip(1);
    match arguments.next().as_deref().and_then(|arg| arg.to_str()) {
        Some("--watch") => {
            let roots = data_roots();
            watch_catalog(|watcher| scan(&roots, Some(watcher)))
        }
        Some("--watch-wallpapers") => {
            let roots: Vec<_> = arguments.map(PathBuf::from).collect();
            watch_catalog(|watcher| wallpapers::scan(&roots, watcher))
        }
        Some("--set-wallpaper") => {
            let source = arguments.next().ok_or_else(|| {
                io::Error::new(io::ErrorKind::InvalidInput, "missing wallpaper path")
            })?;
            wallpapers::apply(Path::new(&source))
        }
        _ => {
            println!("{}", scan(&data_roots(), None));
            Ok(())
        }
    }
}

fn watch_catalog(scan: impl Fn(&Watcher) -> String) -> io::Result<()> {
    let mut previous = String::new();
    let mut output = io::stdout().lock();
    loop {
        let watcher = Watcher::new()?;
        let catalog = scan(&watcher);
        if catalog != previous {
            writeln!(output, "{catalog}")?;
            output.flush()?;
            previous = catalog;
        }
        if !watcher.wait_for_change()? {
            return Ok(());
        }
    }
}
