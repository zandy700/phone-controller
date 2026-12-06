# Test only: real server code, dry-run (prints keys, presses nothing), plain HTTP on 127.0.0.1:<port>.
import asyncio, logging, sys
sys.path.insert(0, sys.argv[1])
import server
port = int(sys.argv[2])
logging.basicConfig(level=logging.WARNING)
async def main():
    ctl = server.Controller(server.Keyboard(dry_run=True))
    srv = server.Server(ctl, server.load_token(), None, port)
    s = await asyncio.start_server(srv.handle, "127.0.0.1", port)
    async with s:
        await asyncio.gather(s.serve_forever(), ctl.run())
asyncio.run(main())
