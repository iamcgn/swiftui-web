/* POSIX calls and constants that wasi-libc leaves out because WASI preview 1 has no way to
   make them. The sweep force-includes this header into a C target that uses one without
   declaring it, so the package builds unmodified and the call fails at run time the way it
   does on a system without the capability. The sweep turns each call on by name
   (-DSWIFTUIWEB_WASI_<name>), so a package's own declaration of another stays its own.
   Upstream tree-sitter's own WASI build makes its one `dup` call (a debug graph printer) do
   nothing; Runestone's vendored copy predates that guard. c-ares and BoringSSL open sockets
   and a wake pipe; a page can open neither, so each call fails with ENOSYS. */
#ifndef SWIFTUIWEB_WASI_POSIX_COMPAT_H
#define SWIFTUIWEB_WASI_POSIX_COMPAT_H
/* Assembly sources in the same target (BoringSSL ships .S files) see this header too. */
#if defined(__wasi__) && !defined(__ASSEMBLER__)
#include <errno.h>
#include <sys/types.h>
#include <sys/socket.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Socket levels and options: wasi-libc defines these for preview 2 only. The values are
   preview 2's (Linux's). */
#ifndef SOL_IP
#define SOL_IP 0
#endif
#ifndef SOL_TCP
#define SOL_TCP 6
#endif
#ifndef SOL_UDP
#define SOL_UDP 17
#endif
#ifndef SOL_IPV6
#define SOL_IPV6 41
#endif
#ifndef SO_REUSEADDR
#define SO_REUSEADDR 2
#endif
#ifndef SO_ERROR
#define SO_ERROR 4
#endif
#ifndef SO_SNDBUF
#define SO_SNDBUF 7
#endif
#ifndef SO_RCVBUF
#define SO_RCVBUF 8
#endif
#ifndef SO_KEEPALIVE
#define SO_KEEPALIVE 9
#endif
/* An error WASI has no number for; Linux's. */
#ifndef EHOSTDOWN
#define EHOSTDOWN 112
#endif

#ifdef SWIFTUIWEB_WASI_dup
static inline int dup(int fd) { (void)fd; errno = ENOSYS; return -1; }
#endif
#ifdef SWIFTUIWEB_WASI_pipe
static inline int pipe(int fds[2]) { (void)fds; errno = ENOSYS; return -1; }
#endif
#ifdef SWIFTUIWEB_WASI_socket
static inline int socket(int domain, int type, int protocol) {
    (void)domain; (void)type; (void)protocol; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_connect
static inline int connect(int fd, const struct sockaddr *addr, socklen_t len) {
    (void)fd; (void)addr; (void)len; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_bind
static inline int bind(int fd, const struct sockaddr *addr, socklen_t len) {
    (void)fd; (void)addr; (void)len; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_listen
static inline int listen(int fd, int backlog) { (void)fd; (void)backlog; errno = ENOSYS; return -1; }
#endif
#ifdef SWIFTUIWEB_WASI_sendto
static inline ssize_t sendto(int fd, const void *buf, size_t len, int flags,
                             const struct sockaddr *addr, socklen_t addrlen) {
    (void)fd; (void)buf; (void)len; (void)flags; (void)addr; (void)addrlen; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_recvfrom
static inline ssize_t recvfrom(int fd, void *buf, size_t len, int flags,
                               struct sockaddr *addr, socklen_t *addrlen) {
    (void)fd; (void)buf; (void)len; (void)flags; (void)addr; (void)addrlen; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_getsockname
static inline int getsockname(int fd, struct sockaddr *addr, socklen_t *len) {
    (void)fd; (void)addr; (void)len; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_getpeername
static inline int getpeername(int fd, struct sockaddr *addr, socklen_t *len) {
    (void)fd; (void)addr; (void)len; errno = ENOSYS; return -1;
}
#endif
#ifdef SWIFTUIWEB_WASI_setsockopt
static inline int setsockopt(int fd, int level, int name, const void *value, socklen_t len) {
    (void)fd; (void)level; (void)name; (void)value; (void)len; errno = ENOSYS; return -1;
}
#endif

#ifdef __cplusplus
}
#endif
#endif
#endif
