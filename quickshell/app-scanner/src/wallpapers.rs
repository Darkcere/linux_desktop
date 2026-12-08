use crate::{directory_entries, home_path, json_string, Watcher};
use std::collections::HashSet;
use std::fs;
use std::io;
use std::os::unix::fs::{symlink, MetadataExt};
use std::path::{Path, PathBuf};

pub fn scan(roots: &[PathBuf], watcher: &Watcher) -> String {
    let mut entries = Vec::new();
    let mut seen = HashSet::new();
    for root in roots {
        let mut directories = vec![root.clone()];
        while let Some(directory) = directories.pop() {
            watcher.add(&directory);
            for path in directory_entries(&directory) {
                let Ok(metadata) = fs::symlink_metadata(&path) else {
                    continue;
                };
                if metadata.is_dir() {
                    if path.file_name().is_some_and(|name| name != ".git") {
                        directories.push(path);
                    }
                } else if metadata.is_file() && is_wallpaper(&path) && seen.insert(path.clone()) {
                    entries.push(format!(
                        "[{},{},{}]",
                        json_string(&path.to_string_lossy()),
                        json_string(&root.to_string_lossy()),
                        json_string(&format!(
                            "{}-{}-{}",
                            metadata.ino(),
                            metadata.mtime(),
                            metadata.mtime_nsec()
                        )),
                    ));
                }
            }
        }
    }
    format!("[{}]", entries.join(","))
}

fn is_wallpaper(path: &Path) -> bool {
    matches!(
        path.extension()
            .and_then(|ext| ext.to_str())
            .map(str::to_ascii_lowercase)
            .as_deref(),
        Some("png" | "jpg" | "jpeg" | "webp" | "gif")
    )
}

pub fn apply(source: &Path) -> io::Result<()> {
    if !source.is_absolute() || !source.is_file() {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "wallpaper must be an existing absolute file",
        ));
    }

    let wallpaper = home_path(".current.wall");
    let selection = home_path(".current_wall_path");
    let previous = match fs::read(&selection) {
        Ok(bytes) => Some(bytes),
        Err(error) if error.kind() == io::ErrorKind::NotFound => None,
        Err(error) => return Err(error),
    };
    let staging = home_path(&format!(".quickshell-wallpaper-{}", std::process::id()));
    fs::create_dir(&staging)?;
    let result = publish(source, &wallpaper, &selection, &staging, previous);
    let _ = fs::remove_dir_all(staging);
    result
}

fn publish(
    source: &Path,
    wallpaper: &Path,
    selection: &Path,
    staging: &Path,
    previous: Option<Vec<u8>>,
) -> io::Result<()> {
    let link = staging.join("wallpaper");
    let path = staging.join("selection");
    symlink(source, &link)?;
    fs::write(&path, source.as_os_str().as_encoded_bytes())?;
    fs::rename(&path, selection)?;
    if let Err(error) = fs::rename(link, wallpaper) {
        if let Some(previous) = previous {
            fs::write(&path, previous)?;
            fs::rename(path, selection)?;
        } else {
            fs::remove_file(selection)?;
        }
        return Err(error);
    }
    Ok(())
}
