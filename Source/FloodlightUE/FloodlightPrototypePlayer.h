#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "FloodlightPrototypePlayer.generated.h"

UCLASS()
class FLOODLIGHTUE_API AFloodlightPrototypePlayer : public AActor
{
    GENERATED_BODY()

public:
    AFloodlightPrototypePlayer();

    void SetTeamColor(const FLinearColor& Color);

private:
    UPROPERTY(VisibleAnywhere)
    USceneComponent* SceneRoot;

    UPROPERTY(VisibleAnywhere)
    class UStaticMeshComponent* Body;

    UPROPERTY(VisibleAnywhere)
    class UStaticMeshComponent* Head;
};
