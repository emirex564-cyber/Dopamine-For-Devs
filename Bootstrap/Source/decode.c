#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <zstd.h>

static int decompress(FILE *input, FILE *output)
{
    ZSTD_DStream *stream = ZSTD_createDStream();
    if (!stream) {
        fputs("Could not allocate ZSTD decoder\n", stderr);
        return 1;
    }

    size_t remaining = ZSTD_initDStream(stream);
    int result = 1;
    if (ZSTD_isError(remaining)) {
        fprintf(stderr, "Could not initialize ZSTD decoder: %s\n", ZSTD_getErrorName(remaining));
        goto done;
    }

    unsigned char input_bytes[8192], output_bytes[8192];
    int received_input = 0;
    for (;;) {
        size_t count = fread(input_bytes, 1, sizeof input_bytes, input);
        if (!count) {
            if (ferror(input)) {
                perror("Could not read source archive");
            } else if (!received_input || remaining != 0) {
                fputs("Empty or truncated ZSTD archive\n", stderr);
            } else {
                result = 0;
            }
            break;
        }

        received_input = 1;
        ZSTD_inBuffer in = {input_bytes, count, 0};
        for (;;) {
            ZSTD_outBuffer out = {output_bytes, sizeof output_bytes, 0};
            remaining = ZSTD_decompressStream(stream, &out, &in);
            if (ZSTD_isError(remaining)) {
                fprintf(stderr, "Could not decode archive: %s\n", ZSTD_getErrorName(remaining));
                goto done;
            }
            if (fwrite(output_bytes, 1, out.pos, output) != out.pos) {
                perror("Could not write decoded archive");
                goto done;
            }
            if (in.pos == in.size && (out.pos < out.size || remaining == 0))
                break;
        }
    }

done:
    ZSTD_freeDStream(stream);
    return result;
}

int main(int argc, char **argv)
{
    if (argc != 3) {
        fprintf(stderr, "Usage: %s SOURCE.tar.zst OUTPUT.tar\n", argv[0]);
        return 2;
    }
    FILE *input = fopen(argv[1], "rb");
    if (!input) {
        perror(argv[1]);
        return 1;
    }
    const char suffix[] = ".dopamine.XXXXXX";
    char *temporary = malloc(strlen(argv[2]) + sizeof suffix);
    if (!temporary) {
        perror("Could not allocate temporary path");
        fclose(input);
        return 1;
    }
    strcpy(temporary, argv[2]);
    strcat(temporary, suffix);
    int fd = mkstemp(temporary);
    if (fd < 0) {
        perror("Could not create temporary output");
        free(temporary);
        fclose(input);
        return 1;
    }
    FILE *output = fdopen(fd, "wb");
    int result = 1;
    if (!output) {
        perror("Could not open temporary output");
        close(fd);
    } else {
        result = decompress(input, output);
        if (fclose(output) != 0) {
            perror("Could not finish decoded archive");
            result = 1;
        }
    }
    fclose(input);
    if (!result && rename(temporary, argv[2]) != 0) {
        perror("Could not publish decoded archive");
        result = 1;
    }
    if (result) unlink(temporary);
    free(temporary);
    return result;
}
