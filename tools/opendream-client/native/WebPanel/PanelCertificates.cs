using System.Formats.Asn1;
using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace Civ13.Launcher.WebPanel;

// HTTPS for a panel on a home network address. The launcher makes its own small certificate authority, signs one
// server certificate for exactly the panel's IPv4 address with it, then throws the authority's private key away:
// nothing can ever be signed with it again. The phone installs the authority's public certificate (ca.cer) once.
// The authority is also name-constrained to that one address, so even its certificate cannot vouch for anything else.
// A new address (or an expiring certificate) makes a new authority, and the phone installs the new ca.cer.
public static class PanelCertificates {
    public const string ServerFile = "server.pfx";
    public const string AuthorityFile = "ca.cer";
    // Apple accepts at most 825 days for a server certificate under a user-installed authority.
    public static readonly TimeSpan ServerLifetime = TimeSpan.FromDays(800);
    public static readonly TimeSpan RenewBefore = TimeSpan.FromDays(30);

    public static (X509Certificate2 Server, byte[] AuthorityDer, bool Created) Ensure(string stateDir, IPAddress address, DateTimeOffset now) {
        Directory.CreateDirectory(stateDir);
        var serverPath = Path.Combine(stateDir, ServerFile);
        var authorityPath = Path.Combine(stateDir, AuthorityFile);
        if (File.Exists(serverPath) && File.Exists(authorityPath)) {
            try {
                var existing = Load(File.ReadAllBytes(serverPath));
                var authority = File.ReadAllBytes(authorityPath);
                if (existing.HasPrivateKey && Covers(existing, address) && existing.NotAfter.ToUniversalTime() > (now + RenewBefore).UtcDateTime
                        && existing.NotBefore.ToUniversalTime() <= now.UtcDateTime && IssuedBy(existing, authority))
                    return (existing, authority, false);
                existing.Dispose();
            } catch (CryptographicException) { }
        }
        var (pfx, der) = Create(address, now);
        Write(authorityPath, der);
        Write(serverPath, pfx);
        return (Load(pfx), der, true);
    }

    // Returns the server certificate with its key (PKCS #12, no password: it lives in the operator's own
    // launcher data folder) and the authority's public certificate (DER).
    public static (byte[] Pfx, byte[] AuthorityDer) Create(IPAddress address, DateTimeOffset now) {
        if (address.AddressFamily != System.Net.Sockets.AddressFamily.InterNetwork) throw new ArgumentException("IPv4 only.", nameof(address));
        using var authorityKey = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var authorityRequest = new CertificateRequest($"CN=Civ13 launcher panel {address}, O=Civ13 launcher (this PC only)", authorityKey, HashAlgorithmName.SHA256);
        authorityRequest.CertificateExtensions.Add(new X509BasicConstraintsExtension(true, true, 0, true));
        authorityRequest.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.KeyCertSign | X509KeyUsageFlags.CrlSign, true));
        authorityRequest.CertificateExtensions.Add(new X509SubjectKeyIdentifierExtension(authorityRequest.PublicKey, false));
        authorityRequest.CertificateExtensions.Add(new X509Extension("2.5.29.30", NameConstraint(address), true));
        var start = now.AddMinutes(-5);
        using var authority = authorityRequest.CreateSelfSigned(start, now + ServerLifetime + TimeSpan.FromDays(1));

        using var serverKey = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var request = new CertificateRequest($"CN={address}", serverKey, HashAlgorithmName.SHA256);
        request.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, true));
        request.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature, true));
        request.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension([new Oid("1.3.6.1.5.5.7.3.1")], false));
        var names = new SubjectAlternativeNameBuilder();
        names.AddIpAddress(address);
        request.CertificateExtensions.Add(names.Build(true));
        request.CertificateExtensions.Add(new X509SubjectKeyIdentifierExtension(request.PublicKey, false));
        request.CertificateExtensions.Add(X509AuthorityKeyIdentifierExtension.CreateFromCertificate(authority, true, false));
        var serial = RandomNumberGenerator.GetBytes(16);
        serial[0] &= 0x7F;
        using var signed = request.Create(authority, start, now + ServerLifetime, serial);
        using var withKey = signed.CopyWithPrivateKey(serverKey);
        // authorityKey is disposed here: the authority can never sign again.
        return (withKey.Export(X509ContentType.Pkcs12), authority.RawData);
    }

    public static string Fingerprint(byte[] der) => Convert.ToHexString(SHA256.HashData(der));

    // NameConstraints { permittedSubtrees [0] { GeneralSubtree { iPAddress [7] address + 255.255.255.255 } } }
    internal static byte[] NameConstraint(IPAddress address) {
        var writer = new AsnWriter(AsnEncodingRules.DER);
        using (writer.PushSequence()) {
            using (writer.PushSequence(new Asn1Tag(TagClass.ContextSpecific, 0)))
            using (writer.PushSequence())
                writer.WriteOctetString([.. address.GetAddressBytes(), 255, 255, 255, 255], new Asn1Tag(TagClass.ContextSpecific, 7));
        }
        return writer.Encode();
    }

    private static X509Certificate2 Load(byte[] pfx) => new(pfx, (string?)null, X509KeyStorageFlags.UserKeySet);

    private static bool Covers(X509Certificate2 certificate, IPAddress address) =>
        certificate.Extensions.OfType<X509SubjectAlternativeNameExtension>().Any(names => names.EnumerateIPAddresses().Contains(address));

    private static bool IssuedBy(X509Certificate2 server, byte[] authorityDer) {
        try {
            using var authority = new X509Certificate2(authorityDer);
            return server.Issuer == authority.Subject && authority.GetECDsaPublicKey() is { } key
                && key.VerifyData(TbsOf(server.RawData), SignatureOf(server.RawData), HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence);
        } catch (Exception error) when (error is CryptographicException or AsnContentException) {
            return false;
        }
    }

    private static byte[] TbsOf(byte[] der) {
        var reader = new AsnReader(der, AsnEncodingRules.DER).ReadSequence();
        return reader.ReadEncodedValue().ToArray();
    }

    private static byte[] SignatureOf(byte[] der) {
        var reader = new AsnReader(der, AsnEncodingRules.DER).ReadSequence();
        reader.ReadEncodedValue();
        reader.ReadEncodedValue();
        return reader.ReadBitString(out _);
    }

    private static void Write(string path, byte[] bytes) {
        var temporary = path + ".tmp";
        File.WriteAllBytes(temporary, bytes);
        File.Move(temporary, path, true);
    }
}
