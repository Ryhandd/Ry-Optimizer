package com.ryhandd.ryoptimizer;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;

/** Client of the module's local service (scripts/bridge.sh): sends one ctl.sh command, returns its output. */
final class Ctl {
    private static final int PORT = 47321;

    private Ctl() {
    }

    static String call(String args) throws Exception {
        try (Socket s = new Socket()) {
            s.connect(new InetSocketAddress("127.0.0.1", PORT), 2000);
            s.setSoTimeout(180000);
            OutputStream o = s.getOutputStream();
            o.write((args + "\n").getBytes(StandardCharsets.UTF_8));
            o.flush();
            InputStream in = s.getInputStream();
            ByteArrayOutputStream buf = new ByteArrayOutputStream();
            byte[] b = new byte[8192];
            int n;
            while ((n = in.read(b)) > 0) buf.write(b, 0, n);
            return buf.toString("UTF-8").trim();
        }
    }
}
