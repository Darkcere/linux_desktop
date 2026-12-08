use std::ffi::CString;
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::ffi::OsStrExt;
use std::path::Path;

pub struct Watcher(OwnedFd);

impl Watcher {
    pub fn new() -> io::Result<Self> {
        let fd = unsafe { libc::inotify_init1(libc::IN_CLOEXEC | libc::IN_NONBLOCK) };
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(Self(unsafe { OwnedFd::from_raw_fd(fd) }))
    }

    pub fn add(&self, path: &Path) {
        let Some(existing) = path.ancestors().find(|ancestor| ancestor.exists()) else {
            return;
        };
        if let Ok(path) = CString::new(existing.as_os_str().as_bytes()) {
            let mask = libc::IN_CLOSE_WRITE
                | libc::IN_ATTRIB
                | libc::IN_CREATE
                | libc::IN_DELETE
                | libc::IN_MOVED_FROM
                | libc::IN_MOVED_TO
                | libc::IN_DELETE_SELF
                | libc::IN_MOVE_SELF;
            unsafe { libc::inotify_add_watch(self.0.as_raw_fd(), path.as_ptr(), mask) };
        }
    }

    pub fn wait_for_change(&self) -> io::Result<bool> {
        let mut fds = [
            libc::pollfd {
                fd: self.0.as_raw_fd(),
                events: libc::POLLIN,
                revents: 0,
            },
            libc::pollfd {
                fd: libc::STDIN_FILENO,
                events: libc::POLLIN,
                revents: 0,
            },
        ];
        let mut timeout = -1;
        let mut buffer = [0u8; 8192];
        loop {
            let ready = unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, timeout) };
            if ready == 0 {
                return Ok(true);
            }
            if ready < 0 {
                let error = io::Error::last_os_error();
                if error.kind() == io::ErrorKind::Interrupted {
                    continue;
                }
                return Err(error);
            }
            if fds[1].revents & (libc::POLLIN | libc::POLLHUP | libc::POLLERR) != 0 {
                let read =
                    unsafe { libc::read(fds[1].fd, buffer.as_mut_ptr().cast(), buffer.len()) };
                return Ok(read > 0);
            }
            if fds[0].revents & libc::POLLIN != 0 {
                unsafe { libc::read(fds[0].fd, buffer.as_mut_ptr().cast(), buffer.len()) };
                // Installers often write the desktop entry and icon separately.
                timeout = 200;
            }
        }
    }
}
