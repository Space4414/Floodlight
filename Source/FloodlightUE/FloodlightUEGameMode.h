#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "FloodlightUEGameMode.generated.h"

UCLASS()
class FLOODLIGHTUE_API AFloodlightUEGameMode : public AGameModeBase
{
    GENERATED_BODY()

public:
    AFloodlightUEGameMode();

protected:
    virtual void BeginPlay() override;

private:
    void SpawnPrototypePitch();
    void SpawnTeams();
    void SpawnBall();
    void SpawnBroadcastCamera();

    TSubclassOf<class AFloodlightPrototypePlayer> PlayerClass;
    TSubclassOf<class AFloodlightPrototypeBall> BallClass;
};
