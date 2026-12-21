/* href: the links out of the page, which the page lists and a program only names (href@0).
 * `href` prints them, "NAME<tab>TEXT" a line; `href NAME` asks the page to offer that one: the page
 * shows its own text and address, and the person's click there opens it in a new tab. */
#include <stdio.h>
#include <string.h>

#include <dolly/http.h>

static size_t print(const void *bytes, size_t length, void *context) {
  (void)context;
  return fwrite(bytes, 1, length, stdout);
}

int main(int argc, char **argv) {
  if (argc > 2 || (argc == 2 && argv[1][0] == '-')) {
    fputs("usage: href         the page's links: NAME, a tab, its text\n"
          "       href NAME    ask the page to offer that link; a click there opens it in a new tab\n", stderr);
    return 2;
  }
  char url[128];
  if (snprintf(url, sizeof(url), "https://href.dolly.invalid/%s", argc == 2 ? argv[1] : "") >= (int)sizeof(url)) {
    fputs("href: a link's name has at most 32 characters\n", stderr);
    return 2;
  }
  dolly_http_request request = {.method = "GET", .url = url, .headers = "", .write = print};
  dolly_http_response response = {0};
  const int failed = dolly_http_perform(&request, &response);
  const unsigned status = response.status;
  dolly_http_response_dispose(&response);
  if (failed == -ENOSYS) fputs("href: this session has no http@0 and href@0 (nena enable http href)\n", stderr);
  else if (failed == -EACCES) fputs("href: this page lists no links (href@0 is not enabled), or the name is not one a link can have\n", stderr);
  else if (failed != 0) fprintf(stderr, "href: %s\n", dolly_http_error_message(-failed));
  else if (status == 404) fprintf(stderr, "href: the page lists no link named %s; href lists them\n", argv[1]);
  return failed != 0 || status >= 400 ? 1 : 0;
}
