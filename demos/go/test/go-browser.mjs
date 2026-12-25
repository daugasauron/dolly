// The Go toolchain in a go-tools session, under the page's default HTTP
// policy: go build compiles a program that starts a child, pipes and sleeps,
// and the program runs; a goroutine reading an empty pipe or the terminal
// leaves the others running; signal.Notify receives Ctrl-C and SIGTERM;
// syscall.Exec replaces the program; gofmt finds and fixes a file; esbuild,
// built by go, bundles TypeScript; go get fetches a module from
// proxy.golang.org (checked against sum.golang.org), and go run runs a program
// built with it, whose http.Get reads an HTTPS URL. The test answers for both
// services (module-proxy.mjs). In Firefox: images are built with Go in Chrome.
// Usage: [DOLLY_BROWSER=chromium] node demos/go/test/go-browser.mjs
import assert from "node:assert/strict";
import { demoTest, writeCommand } from "../../browser.mjs";
import { moduleProxy } from "./fixtures/module-proxy.mjs";

// One program, since a link is most of a small build's time: what it does is its first argument.
const program = `package main

import (
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"strings"
	"sync/atomic"
	"syscall"
	"time"
)

func main() {
	if len(os.Args) == 2 {
		map[string]func(){"blocked": blocked, "notify": notify, "exec": replaced}[os.Args[1]]()
		return
	}
	out, err := exec.Command("echo", "child").Output()
	if err != nil {
		panic(err)
	}
	done := make(chan string)
	go func() { time.Sleep(10 * time.Millisecond); done <- "slept" }()
	r, w, _ := os.Pipe()
	go func() { fmt.Fprint(w, "piped"); w.Close() }()
	piped := make([]byte, 5)
	n, _ := r.Read(piped)
	fmt.Println("GO-OK", strings.TrimSpace(string(out)), <-done, string(piped[:n]), len(os.Args))
}

// A goroutine reads standard input while main ticks: a Dolly program is one
// thread, and the read must not stop the others.
func blocked() {
	var ticks atomic.Int32
	read := make(chan int32, 1)
	go func() {
		buffer := make([]byte, 16)
		os.Stdin.Read(buffer)
		read <- ticks.Load()
	}()
	for range 5 {
		time.Sleep(50 * time.Millisecond)
		ticks.Add(1)
	}
	select {
	case seen := <-read:
		fmt.Println("READ-AFTER-TICKS", seen)
	default:
		fmt.Println("TICKS-WHILE-READING", ticks.Load())
	}
}

func notify() {
	c := make(chan os.Signal, 1)
	signal.Notify(c, os.Interrupt, syscall.SIGTERM)
	fmt.Println("SIGNAL-READY")
	fmt.Println("GOT", <-c)
	os.Exit(3)
}

func replaced() {
	fmt.Println("missing:", syscall.Exec("/no/such/program", []string{"x"}, os.Environ()))
	fmt.Println("exec returned:", syscall.Exec("/bin/echo", []string{"echo", "replaced", "by", "exec"}, nil))
}
`;
const greeting = "example.com/dolly/greeting", proxy = moduleProxy(greeting, "v1.2.0",
  'package greeting\n\nfunc Hello(name string) string { return "hello " + name }\n');
const module = `package main

import (
	"fmt"
	"io"
	"net/http"

	"${greeting}"
)

func main() {
	fmt.Println(greeting.Hello("module"))
	resp, err := http.Get("https://proxy.golang.org/${greeting}/@v/v1.2.0.mod")
	if err != nil {
		panic(err)
	}
	body, _ := io.ReadAll(resp.Body)
	fmt.Printf("%d %s", resp.StatusCode, body)
}
`;
await demoTest("go", { image: "go-tools", browser: process.env.DOLLY_BROWSER ?? "firefox", timeout: 1_800_000 }, async ({ open }) => {
  const { run, start, page, text, waitText } = await open({ setup: proxy.answer });
  await run("mkdir -p /tmp/tour && cd /tmp/tour");
  await run(writeCommand("main.go", program));
  await run("go build -o tour main.go && ./tour a b > out.txt && test \"$(cat out.txt)\" = 'GO-OK child slept piped 3'");
  // An empty pipe, then the terminal with no key typed.
  await run("sleep 2 | ./tour blocked > pipe.txt && grep -qx 'TICKS-WHILE-READING 5' pipe.txt");
  await run("timeout 10 ./tour blocked > tty.txt; grep -qx 'TICKS-WHILE-READING 5' tty.txt");

  const interrupted = start("./tour notify");
  await waitText(/\nSIGNAL-READY/);
  await page.keyboard.press("Control+c");
  assert.equal(await interrupted.done, 3, await text());
  await waitText(/\nGOT interrupt/);
  await run("./tour notify > term.txt & pid=$!; until grep -q SIGNAL-READY term.txt; do sleep 0.1; done; " +
    "kill -TERM $pid; wait $pid; test $? = 3 && grep -q 'GOT terminated' term.txt");

  await run("./tour exec > exec.txt");
  await run("grep -qx 'missing: No such file or directory' exec.txt && grep -qx 'replaced by exec' exec.txt && ! grep -q 'exec returned' exec.txt");

  await run(writeCommand("messy.go", "package main\nfunc main( ) { println( 1 ) }"));
  await run("test \"$(gofmt -l messy.go)\" = messy.go && gofmt -w messy.go && test -z \"$(gofmt -l messy.go)\"");
  await run(writeCommand("app.ts", "const answer: number = 6 * 7\nexport default answer"));
  await run("esbuild app.ts --format=esm --outfile=app.js && grep -q 'answer = 6 \\* 7' app.js");

  await run("mkdir -p /tmp/module && cd /tmp/module && go mod init example.com/probe");
  await run(writeCommand("main.go", module));
  await run(`GOSUMDB='${proxy.sumKey}' go get ${greeting}`);
  assert.ok(proxy.requests.some(url => url.startsWith("https://sum.golang.org/lookup/")), proxy.requests.join("\n"));
  await run(`go run . > out.txt && grep -qx 'hello module' out.txt && grep -qx '200 module ${greeting}' out.txt`);
});
