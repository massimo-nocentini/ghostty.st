/* pgt-launch DIRECTORY PROGRAM [ARG...]
 *
 * tty_spawn (the VM's libtty) executes this instead of the program, because the
 * child of a fork inherits from the VM things a shell must not have: ignored
 * signals (SIGPIPE always; SIGINT too when the VM was started in the background
 * by a script, and then Ctrl-C does nothing) and the descriptors of the image's
 * .changes and .sources files. */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void close_from_3(void) {
#ifdef CLOSE_RANGE_UNSHARE
  if (close_range(3, ~0U, 0) == 0) return;
#endif
  DIR *d = opendir("/proc/self/fd");
  if (!d) return;
  int keep = dirfd(d);
  for (struct dirent *e; (e = readdir(d));) { int fd = atoi(e->d_name); if (fd > 2 && fd != keep) close(fd); }
  closedir(d);
}

int main(int argc, char **argv) {
  if (argc < 3) { fprintf(stderr, "usage: pgt-launch DIRECTORY PROGRAM [ARG...]\n"); return 127; }
  struct sigaction dfl; memset(&dfl, 0, sizeof dfl); dfl.sa_handler = SIG_DFL;
  for (int s = 1; s < NSIG; s++) if (s != SIGKILL && s != SIGSTOP) sigaction(s, &dfl, NULL);
  sigset_t none; sigemptyset(&none); sigprocmask(SIG_SETMASK, &none, NULL);
  close_from_3();
  if (chdir(argv[1]) != 0) fprintf(stderr, "%s: %s\n", argv[1], strerror(errno));
  execv(argv[2], argv + 2);
  fprintf(stderr, "%s: %s\n", argv[2], strerror(errno));
  return 127;
}
