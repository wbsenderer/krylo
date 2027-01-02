// Started by Chrome for the "Claude in Krylo" extension, one per profile.
//
// Chrome talks to a program over its standard input and output; Krylo listens
// on a socket only this user can open. This carries bytes between the two and
// understands none of them. It lives as long as both ends do.

#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

// 1 when something was carried, 0 when the source has ended or failed.
static int carry(int from, int to) {
    char bytes[16384];
    ssize_t count;
    do { count = read(from, bytes, sizeof bytes); } while (count < 0 && errno == EINTR);
    if (count <= 0) return 0;
    for (ssize_t done = 0; done < count;) {
        ssize_t part = write(to, bytes + done, (size_t)(count - done));
        if (part < 0 && errno == EINTR) continue;
        if (part <= 0) return 0;
        done += part;
    }
    return 1;
}

int main(void) {
    signal(SIGPIPE, SIG_IGN);
    struct sockaddr_un address = { .sun_family = AF_UNIX };
    const char *given = getenv("KRYLO_CLAUDE_SOCKET");
    const char *home = getenv("HOME");
    int length = given
        ? snprintf(address.sun_path, sizeof address.sun_path, "%s", given)
        : snprintf(address.sun_path, sizeof address.sun_path,
                   "%s/Library/Application Support/Krylo/claude.sock", home ? home : "");
    if (length <= 0 || (size_t)length >= sizeof address.sun_path) return 1;
    int krylo = socket(AF_UNIX, SOCK_STREAM, 0);
    // Krylo is not running. The extension tries again by itself.
    if (krylo < 0 || connect(krylo, (struct sockaddr *)&address, sizeof address) != 0) return 1;
    struct pollfd ends[2] = {
        { .fd = STDIN_FILENO, .events = POLLIN },
        { .fd = krylo, .events = POLLIN },
    };
    for (;;) {
        if (poll(ends, 2, -1) < 0) {
            if (errno == EINTR) continue;
            return 1;
        }
        if (ends[0].revents && !carry(STDIN_FILENO, krylo)) return 0;
        if (ends[1].revents && !carry(krylo, STDOUT_FILENO)) return 0;
    }
}
