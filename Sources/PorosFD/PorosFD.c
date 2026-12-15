#include "PorosFD.h"

#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

int poros_send_fds(int socket, const int *fds, size_t count) {
    size_t bytes = count * sizeof(int);
    unsigned char control[CMSG_SPACE(bytes)] __attribute__((aligned(__alignof__(struct cmsghdr))));
    char marker = 0;
    struct iovec data = { &marker, 1 };
    memset(control, 0, sizeof(control));
    struct msghdr message = { .msg_iov = &data, .msg_iovlen = 1,
                              .msg_control = control, .msg_controllen = (socklen_t)sizeof(control) };
    struct cmsghdr *header = CMSG_FIRSTHDR(&message);
    header->cmsg_len = (socklen_t)CMSG_LEN(bytes);
    header->cmsg_level = SOL_SOCKET;
    header->cmsg_type = SCM_RIGHTS;
    memcpy(CMSG_DATA(header), fds, bytes);
    return (int)sendmsg(socket, &message, 0);
}

int poros_receive_fds(int socket, int *fds, size_t count) {
    // Allow one extra descriptor so an oversized message cannot hide in alignment padding.
    size_t bytes = (count + 1) * sizeof(int);
    unsigned char control[CMSG_SPACE(bytes)] __attribute__((aligned(__alignof__(struct cmsghdr))));
    char marker;
    struct iovec data = { &marker, 1 };
    struct msghdr message = { .msg_iov = &data, .msg_iovlen = 1,
                              .msg_control = control, .msg_controllen = (socklen_t)sizeof(control) };
    int result = (int)recvmsg(socket, &message, 0);
    if (result <= 0) return result;

    size_t received = 0;
    int valid = marker == 0 && !(message.msg_flags & (MSG_CTRUNC | MSG_TRUNC));
    for (struct cmsghdr *header = CMSG_FIRSTHDR(&message); header;
         header = CMSG_NXTHDR(&message, header)) {
        if (header->cmsg_level != SOL_SOCKET || header->cmsg_type != SCM_RIGHTS ||
            header->cmsg_len < CMSG_LEN(0)) {
            valid = 0;
            continue;
        }
        size_t length = header->cmsg_len - CMSG_LEN(0);
        if (length % sizeof(int)) valid = 0;
        int *incoming = (int *)CMSG_DATA(header);
        for (size_t index = 0; index < length / sizeof(int); index++) {
            int fd = incoming[index];
            if (received == count || fcntl(fd, F_SETFD, FD_CLOEXEC) == -1) {
                close(fd);
                valid = 0;
            } else {
                fds[received++] = fd;
            }
        }
    }
    if (valid && received == count) return 1;
    for (size_t index = 0; index < received; index++) close(fds[index]);
    errno = EBADMSG;
    return -1;
}
