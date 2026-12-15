#include <stddef.h>

int poros_send_fds(int socket, const int *fds, size_t count);
int poros_receive_fds(int socket, int *fds, size_t count);
