// SPDX-License-Identifier: AGPL-3.0-only
namespace MerchantKnights.Editor
{
    public static class CaptureMigrationStage
    {
        public static void Run(){CaptureOriginalFrontend.Run();CaptureReviewTown.Run();CaptureTownScene.Run();}
    }
}
