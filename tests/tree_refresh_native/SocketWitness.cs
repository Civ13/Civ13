// Disposable, separately identifiable sender. The parent owns all local receivers.
using System;
using System.Net;
using System.Net.Sockets;
using System.Text;

class SocketWitness
{
    static int Main(string[] args)
    {
        IPAddress address = IPAddress.Parse(args[0]);
        bool tcp = args[2] == "tcp";
        using (var socket = new Socket(address.AddressFamily,
                   tcp ? SocketType.Stream : SocketType.Dgram,
                   tcp ? ProtocolType.Tcp : ProtocolType.Udp))
        {
            socket.SendTimeout = 1500;
            try
            {
                socket.Connect(new IPEndPoint(address, int.Parse(args[1])));
                socket.Send(Encoding.ASCII.GetBytes(args[3]));
                Console.WriteLine("sent");
            }
            catch (SocketException error)
            {
                Console.WriteLine(error.ErrorCode);
            }
        }
        return 0;
    }
}
