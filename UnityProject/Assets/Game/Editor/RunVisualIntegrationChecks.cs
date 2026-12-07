// SPDX-License-Identifier: AGPL-3.0-only
namespace MerchantKnights.Editor
{
    public static class RunVisualIntegrationChecks
    {
        public static void Run(){PrepareTownCatalog.Run();ColorContractProbe.Run();}
    }
}
