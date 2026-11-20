use std::collections::HashSet;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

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

fn desktop_files(directory: &Path) -> Vec<PathBuf> {
    let mut files = fs::read_dir(directory)
        .into_iter()
        .flatten()
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.extension().is_some_and(|ext| ext == "desktop"))
        .collect::<Vec<_>>();
    files.sort();
    files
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
            character if character.is_control() => format!("\\u{:04x}", character as u32).chars().collect(),
            character => vec![character],
        })
        .collect()
}

fn json_string(value: &str) -> String {
    format!("\"{}\"", json_escape(value))
}

fn main() {
    let directories = [
        PathBuf::from("/usr/share/applications"),
        home_path(".local/share/applications"),
        PathBuf::from("/var/lib/flatpak/exports/share/applications"),
        home_path(".local/share/flatpak/exports/share/applications"),
        home_path("Desktop"),
    ];
    let mut seen_names = HashSet::new();
    let mut apps = Vec::new();

    for directory in directories {
        for path in desktop_files(&directory) {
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
            format!(
                "{{\"name\":{},\"command\":{},\"commandArgs\":[{}],\"icon\":{},\"workingDirectory\":{},\"terminal\":{}}}",
                json_string(&app.name),
                json_string(&app.command_args.join(" ")),
                command,
                json_string(&app.icon),
                json_string(&app.working_directory),
                app.terminal
            )
        })
        .collect::<Vec<_>>()
        .join(",");

    println!("[{}]", output);
}
