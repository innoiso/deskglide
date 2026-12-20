package com.innoiso.deskglide;

import android.content.Context;
import android.net.*;
import android.net.nsd.NsdManager;
import android.net.nsd.NsdServiceInfo;

import java.io.IOException;
import java.net.*;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.TimeUnit;

/**
 * A short-lived LAN-only connection attempt. Always bind to Wi-Fi or Ethernet. Try private
 * addresses on this link before relying on multicast discovery.
 */
final class WifiDialer {
    private static final String SERVICE = "_deskglide._tcp.";
    private final ConnectivityManager networks;
    private final NsdManager discovery;
    private final ArrayBlockingQueue<NsdServiceInfo> found = new ArrayBlockingQueue<>(1);
    private volatile boolean stopped;
    private Socket socket;
    private NsdManager.DiscoveryListener searching;
    private Thread worker;

    WifiDialer(Context app) {
        networks = app.getSystemService(ConnectivityManager.class);
        discovery = app.getSystemService(NsdManager.class);
    }

    private synchronized void use(Socket s) throws IOException {
        if (stopped) {
            s.close();
            throw new IOException("Cancelled");
        }
        socket = s;
    }

    @SuppressWarnings("deprecation")
    private Socket tryLocal(InetAddress host, int port) throws IOException {
        if (host == null
                || host.isLoopbackAddress()
                || host.isMulticastAddress()
                || host.isAnyLocalAddress()
                || port < 1024
                || port > 65535) return null;
        for (Network network : networks.getAllNetworks()) {
            NetworkCapabilities caps = networks.getNetworkCapabilities(network);
            LinkProperties properties = networks.getLinkProperties(network);
            if (caps == null
                    || properties == null
                    || !(caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
                            || caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET))
                    || caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
                    || caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) continue;
            for (LinkAddress local : properties.getLinkAddresses())
                if (local.getAddress().equals(host)) return null;
            boolean direct = false;
            for (RouteInfo route : properties.getRoutes()) {
                if (android.os.Build.VERSION.SDK_INT >= 33
                        && route.getType() != RouteInfo.RTN_UNICAST) continue;
                if (!route.hasGateway()
                        && route.getDestination().getPrefixLength() > 0
                        && route.matches(host)) direct = true;
            }
            if (!direct) continue;
            Socket s = new Socket();
            use(s);
            try {
                network.bindSocket(s);
                s.connect(new InetSocketAddress(host, port), 1500);
                return s;
            } catch (IOException e) {
                s.close();
                if (stopped) throw e;
            }
        }
        return null;
    }

    Socket connect(PairingCode code) throws IOException, InterruptedException {
        synchronized (this) {
            if (stopped) throw new IOException("Cancelled");
            worker = Thread.currentThread();
        }
        try {
            for (InetAddress host : code.addresses) {
                Socket s = tryLocal(host, code.port);
                if (s != null) return s;
            }
            beginSearch(code.name);
            NsdServiceInfo route = found.poll(5500, TimeUnit.MILLISECONDS);
            if (route != null) {
                Socket s = tryLocal(route.getHost(), route.getPort());
                if (s != null) return s;
            }
            throw new IOException("Mac unreachable");
        } finally {
            synchronized (this) {
                worker = null;
                endSearch();
            }
        }
    }

    @SuppressWarnings("deprecation")
    private synchronized void beginSearch(String label) throws IOException {
        if (stopped || discovery == null) throw new IOException("Discovery unavailable");
        searching =
                new NsdManager.DiscoveryListener() {
                    @Override
                    public void onDiscoveryStarted(String type) {}

                    @Override
                    public void onDiscoveryStopped(String type) {}

                    @Override
                    public void onStartDiscoveryFailed(String type, int error) {}

                    @Override
                    public void onStopDiscoveryFailed(String type, int error) {}

                    @Override
                    public void onServiceLost(NsdServiceInfo info) {}

                    @Override
                    public void onServiceFound(NsdServiceInfo candidate) {
                        if (stopped || !label.equals(candidate.getServiceName())) return;
                        try {
                            discovery.resolveService(
                                    candidate,
                                    new NsdManager.ResolveListener() {
                                        @Override
                                        public void onResolveFailed(
                                                NsdServiceInfo info, int error) {}

                                        @Override
                                        public void onServiceResolved(NsdServiceInfo info) {
                                            if (!stopped && label.equals(info.getServiceName()))
                                                found.offer(info);
                                        }
                                    });
                        } catch (RuntimeException ignored) {
                            /* Resolution remains time bounded. */
                        }
                    }
                };
        discovery.discoverServices(SERVICE, NsdManager.PROTOCOL_DNS_SD, searching);
    }

    private void endSearch() {
        if (searching != null) {
            try {
                discovery.stopServiceDiscovery(searching);
            } catch (RuntimeException ignored) {
            }
            searching = null;
        }
    }

    synchronized void cancel() {
        stopped = true;
        if (worker != null) worker.interrupt();
        endSearch();
        if (socket != null)
            try {
                socket.close();
            } catch (IOException ignored) {
            }
    }
}
