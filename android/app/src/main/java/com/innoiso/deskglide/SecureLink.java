package com.innoiso.deskglide;

import org.bouncycastle.tls.CipherSuite;
import org.bouncycastle.tls.PSKTlsClient;
import org.bouncycastle.tls.ProtocolVersion;
import org.bouncycastle.tls.TlsClientProtocol;
import org.bouncycastle.tls.crypto.impl.bc.BcTlsCrypto;

import java.io.IOException;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Arrays;

/** Interoperate with the Apple Network.framework PSK listener. Never fall back to plaintext. */
final class SecureLink {
    static TlsClientProtocol connect(Socket socket, PairingCode code) throws IOException {
        socket.setSoTimeout(4500);
        socket.setTcpNoDelay(true);
        TlsClientProtocol channel =
                new TlsClientProtocol(socket.getInputStream(), socket.getOutputStream());
        PSKTlsClient client =
                new PSKTlsClient(
                        new BcTlsCrypto(new SecureRandom()),
                        code.name.getBytes(StandardCharsets.US_ASCII),
                        code.key) {
                    @Override
                    protected int[] getSupportedCipherSuites() {
                        return new int[] {CipherSuite.TLS_PSK_WITH_AES_128_GCM_SHA256};
                    }

                    @Override
                    protected ProtocolVersion[] getSupportedVersions() {
                        return new ProtocolVersion[] {ProtocolVersion.TLSv12};
                    }
                };
        try {
            channel.connect(client);
            socket.setSoTimeout(1200);
            return channel;
        } finally {
            Arrays.fill(code.key, (byte) 0);
        }
    }
}
