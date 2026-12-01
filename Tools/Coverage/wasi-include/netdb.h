/* <netdb.h> for wasip1, which has no name service. POSIX's declarations, written from the
   standard, so C packages that resolve names (c-ares, BoringSSL's socket helpers) compile
   unmodified for the web; every lookup fails at run time with EAI_SYSTEM and errno ENOSYS,
   as on a system without a resolver. The sweep puts this folder after the SDK's own
   (-idirafter), so an SDK that ships the header uses its own. */
#ifndef SWIFTUIWEB_WASI_NETDB_H
#define SWIFTUIWEB_WASI_NETDB_H
#include <errno.h>
#include <stddef.h>
#include <stdint.h>
#include <sys/socket.h>
#include <netinet/in.h>

#ifdef __cplusplus
extern "C" {
#endif

struct hostent {
    char *h_name;
    char **h_aliases;
    int h_addrtype;
    int h_length;
    char **h_addr_list;
};
#define h_addr h_addr_list[0]

struct netent {
    char *n_name;
    char **n_aliases;
    int n_addrtype;
    uint32_t n_net;
};

struct protoent {
    char *p_name;
    char **p_aliases;
    int p_proto;
};

struct servent {
    char *s_name;
    char **s_aliases;
    int s_port;
    char *s_proto;
};

struct addrinfo {
    int ai_flags;
    int ai_family;
    int ai_socktype;
    int ai_protocol;
    socklen_t ai_addrlen;
    struct sockaddr *ai_addr;
    char *ai_canonname;
    struct addrinfo *ai_next;
};

#define IPPORT_RESERVED 1024

#define AI_PASSIVE     0x01
#define AI_CANONNAME   0x02
#define AI_NUMERICHOST 0x04
#define AI_V4MAPPED    0x08
#define AI_ALL         0x10
#define AI_ADDRCONFIG  0x20
#define AI_NUMERICSERV 0x400

#define NI_NUMERICHOST 0x01
#define NI_NUMERICSERV 0x02
#define NI_NOFQDN      0x04
#define NI_NAMEREQD    0x08
#define NI_DGRAM       0x10
#define NI_NUMERICSCOPE 0x100
#define NI_MAXHOST 1025
#define NI_MAXSERV 32

#define EAI_BADFLAGS -1
#define EAI_NONAME   -2
#define EAI_AGAIN    -3
#define EAI_FAIL     -4
#define EAI_NODATA   -5
#define EAI_FAMILY   -6
#define EAI_SOCKTYPE -7
#define EAI_SERVICE  -8
#define EAI_ADDRFAMILY -9
#define EAI_MEMORY   -10
#define EAI_SYSTEM   -11
#define EAI_OVERFLOW -12

#define HOST_NOT_FOUND 1
#define TRY_AGAIN      2
#define NO_RECOVERY    3
#define NO_DATA        4
#define NO_ADDRESS     NO_DATA

static int h_errno = NO_RECOVERY;

static inline int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints,
                              struct addrinfo **res) {
    (void)node; (void)service; (void)hints;
    if (res) *res = NULL;
    errno = ENOSYS;
    return EAI_SYSTEM;
}
static inline void freeaddrinfo(struct addrinfo *ai) { (void)ai; }
static inline const char *gai_strerror(int code) {
    (void)code;
    return "Name resolution is not available in this environment";
}
static inline int getnameinfo(const struct sockaddr *sa, socklen_t salen, char *host, socklen_t hostlen,
                              char *serv, socklen_t servlen, int flags) {
    (void)sa; (void)salen; (void)host; (void)hostlen; (void)serv; (void)servlen; (void)flags;
    errno = ENOSYS;
    return EAI_SYSTEM;
}
static inline struct hostent *gethostbyname(const char *name) { (void)name; return NULL; }
static inline struct hostent *gethostbyaddr(const void *addr, socklen_t len, int type) {
    (void)addr; (void)len; (void)type; return NULL;
}
static inline struct servent *getservbyname(const char *name, const char *proto) {
    (void)name; (void)proto; return NULL;
}
static inline struct servent *getservbyport(int port, const char *proto) {
    (void)port; (void)proto; return NULL;
}
static inline struct protoent *getprotobyname(const char *name) { (void)name; return NULL; }
static inline struct protoent *getprotobynumber(int proto) { (void)proto; return NULL; }
static inline struct netent *getnetbyname(const char *name) { (void)name; return NULL; }
static inline void sethostent(int stayopen) { (void)stayopen; }
static inline void endhostent(void) {}
static inline struct hostent *gethostent(void) { return NULL; }
static inline void setservent(int stayopen) { (void)stayopen; }
static inline void endservent(void) {}
static inline struct servent *getservent(void) { return NULL; }

#ifdef __cplusplus
}
#endif
#endif
