using System.ServiceProcess;
using SysAdminToolbox.Models;

namespace SysAdminToolbox.Services;

public sealed class WindowsServiceManager
{
    public List<ServiceItem> GetServices()
    {
        var items = new List<ServiceItem>();
        foreach (var sc in ServiceController.GetServices())
        {
            using (sc)
            {
                string startType;
                try { startType = sc.StartType.ToString(); }
                catch { startType = "-"; }

                items.Add(new ServiceItem
                {
                    ServiceName = sc.ServiceName,
                    DisplayName = sc.DisplayName,
                    Status = sc.Status.ToString(),
                    StartType = startType
                });
            }
        }
        return items.OrderBy(s => s.DisplayName, StringComparer.OrdinalIgnoreCase).ToList();
    }

    public void ChangeState(string serviceName, bool start)
    {
        using var sc = new ServiceController(serviceName);
        if (start)
        {
            if (sc.Status == ServiceControllerStatus.Stopped)
            {
                sc.Start();
                sc.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(10));
            }
        }
        else
        {
            if (sc.Status == ServiceControllerStatus.Running && sc.CanStop)
            {
                sc.Stop();
                sc.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(10));
            }
        }
    }
}
