/* Invoke libc system directly, without GnuCOBOL screen suspension. */
#include <stdlib.h>
int cobolify_exec(const char *command)
{
    return system(command);
}
