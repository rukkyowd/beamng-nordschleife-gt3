//all credits go to Agent_Y
angular.module('gaugesScreen', [])
.controller('GaugesScreenController', function($scope, $window) {
  $scope.data = {}
  // overwriting plain javascript function so we can access from within the controller

  $window.updateData = (data) => {
    $scope.$evalAsync(function() {

        if (data.scintillaRacingNumber){
            $scope.data.scintillaRacingNumberVal = data.scintillaRacingNumber
        }
    })
 }
});