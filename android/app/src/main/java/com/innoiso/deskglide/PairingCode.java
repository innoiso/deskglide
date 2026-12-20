package com.innoiso.deskglide;

import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Single-session QR. No URLs, DNS lookups, arbitrary hostnames or persistent credentials. */
final class PairingCode {
    private static final Pattern PATTERN =
            Pattern.compile(
                    "DG([12])\\.(Glide-[a-f0-9]{8})\\.([A-Za-z0-9+/]{43}=)(?::([1-9][0-9]{3,4}):([0-9.,]+))?");
    final String name;
    final byte[] key;
    final int port;
    final List<InetAddress> addresses;

    private PairingCode(String name, byte[] key, int port, List<InetAddress> addresses) {
        this.name = name;
        this.key = key;
        this.port = port;
        this.addresses = List.copyOf(addresses);
    }

    static PairingCode parse(String value) {
        if (value == null || value.length() > 128) return null;
        Matcher m = PATTERN.matcher(value);
        if (!m.matches()) return null;
        boolean routed = "2".equals(m.group(1));
        if (routed != (m.group(4) != null)) return null;
        try {
            byte[] key = Base64.getDecoder().decode(m.group(3));
            if (key.length != 32 || !Base64.getEncoder().encodeToString(key).equals(m.group(3)))
                return null;
            if (!routed) return new PairingCode(m.group(2), key, 0, List.of());
            int port = Integer.parseInt(m.group(4));
            if (port < 1024 || port > 65535) return null;
            List<InetAddress> addresses = new ArrayList<>();
            for (String text : m.group(5).split(",", -1)) {
                String[] parts = text.split("\\.", -1);
                if (parts.length != 4 || addresses.size() == 3) return null;
                byte[] bytes = new byte[4];
                for (int i = 0; i < 4; i++) {
                    if (parts[i].length() > 3 || parts[i].isEmpty()) return null;
                    int n = Integer.parseInt(parts[i]);
                    if (n > 255 || !Integer.toString(n).equals(parts[i])) return null;
                    bytes[i] = (byte) n;
                }
                InetAddress address = InetAddress.getByAddress(bytes);
                if (!(address.isSiteLocalAddress() || address.isLinkLocalAddress())
                        || addresses.contains(address)) return null;
                addresses.add(address);
            }
            return new PairingCode(m.group(2), key, port, addresses);
        } catch (IllegalArgumentException | UnknownHostException ex) {
            return null;
        }
    }
}
