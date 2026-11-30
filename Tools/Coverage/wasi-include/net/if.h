/* <net/if.h> for WASI, which has no network interfaces to name. POSIX's declarations, written
   from the standard, so C packages that list interfaces (c-ares) compile unmodified for the
   web; the calls find no interface at run time. The sweep puts this folder after the SDK's own
   (-idirafter), so an SDK that ships the header uses its own. */
#ifndef SWIFTUIWEB_WASI_NET_IF_H
#define SWIFTUIWEB_WASI_NET_IF_H
#include <errno.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IF_NAMESIZE 16
#define IFNAMSIZ IF_NAMESIZE

#define IFF_UP       0x1
#define IFF_LOOPBACK 0x8
#define IFF_RUNNING  0x40
#define IFF_MULTICAST 0x1000

struct if_nameindex {
    unsigned int if_index;
    char *if_name;
};

static inline unsigned int if_nametoindex(const char *name) { (void)name; errno = ENXIO; return 0; }
static inline char *if_indextoname(unsigned int index, char *name) {
    (void)index; (void)name; errno = ENXIO; return NULL;
}
static inline struct if_nameindex *if_nameindex(void) { errno = ENOSYS; return NULL; }
static inline void if_freenameindex(struct if_nameindex *list) { (void)list; }

#ifdef __cplusplus
}
#endif
#endif
